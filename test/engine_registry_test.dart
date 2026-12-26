import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/audio_engine.dart';
import 'package:sayuri/features/player/data/engine_registry.dart';

/// Only [dispose] is exercised; the rest of the engine surface is never read.
class _FakeEngine implements AudioEngine {
  _FakeEngine({this.fails = false});

  final bool fails;
  int disposeCalls = 0;

  @override
  Future<void> dispose() async {
    disposeCalls++;
    if (fails) throw StateError('cannot close');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      super.noSuchMethod(invocation);
}

class _SyncFakeEngine extends _FakeEngine implements SyncShutdownEngine {
  _SyncFakeEngine({super.fails});

  int shutdownCalls = 0;

  @override
  void shutdownNow() {
    shutdownCalls++;
    if (fails) throw StateError('cannot disarm');
  }
}

void main() {
  test('shutdownNow disarms SyncShutdownEngine synchronously', () {
    final syncFailing = _SyncFakeEngine(fails: true);
    final syncHealthy = _SyncFakeEngine();
    final plain = _FakeEngine();
    EngineRegistry.register(syncFailing);
    EngineRegistry.register(syncHealthy);
    EngineRegistry.register(plain);

    EngineRegistry.shutdownNow();

    expect(syncFailing.shutdownCalls, 1);
    expect(syncFailing.disposeCalls, 0);
    expect(syncHealthy.shutdownCalls, 1);
    expect(syncHealthy.disposeCalls, 0);
    expect(plain.disposeCalls, 1);

    // The set was emptied, so a second shutdownNow is a no-op.
    EngineRegistry.shutdownNow();
    expect(syncHealthy.shutdownCalls, 1);
  });

  test('disposeAll closes every registered engine exactly once', () async {
    final first = _FakeEngine();
    final second = _FakeEngine();
    EngineRegistry.register(first);
    EngineRegistry.register(second);

    await EngineRegistry.disposeAll();

    expect(first.disposeCalls, 1);
    expect(second.disposeCalls, 1);

    // The set was emptied, so a second exit request is a no-op.
    await EngineRegistry.disposeAll();
    expect(first.disposeCalls, 1);
    expect(second.disposeCalls, 1);
  });

  test('forget removes an engine that was already closed', () async {
    final engine = _FakeEngine();
    EngineRegistry.register(engine);
    EngineRegistry.forget(engine);

    await EngineRegistry.disposeAll();

    expect(engine.disposeCalls, 0);
  });

  test('a failing engine does not keep the others open', () async {
    final failing = _FakeEngine(fails: true);
    final healthy = _FakeEngine();
    EngineRegistry.register(failing);
    EngineRegistry.register(healthy);

    await EngineRegistry.disposeAll();

    expect(failing.disposeCalls, 1);
    expect(healthy.disposeCalls, 1);
  });
}
