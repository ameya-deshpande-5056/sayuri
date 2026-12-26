import 'audio_engine.dart';

/// Optional hook for engines holding native FFI callbacks (such as libmpv)
/// that must be disarmed synchronously before the Dart isolate shuts down.
abstract interface class SyncShutdownEngine {
  void shutdownNow();
}

/// The decoders that are currently alive, so the app can close them all before
/// it exits.
///
/// media_kit installs a Dart FFI wakeup callback with libmpv for every player
/// and only clears it in `Player.dispose()` after several async awaits. On
/// Android the activity owns the Flutter engine: finishing the activity
/// destroys it and shuts the Dart isolate down, which deletes that callback.
/// A player still alive at that moment keeps running, its mpv thread calls the
/// freed callback, and the VM aborts with "Callback invoked after it has been
/// deleted" (media-kit#1477). Every engine therefore registers here, and the
/// exit paths disarm/dispose them before the isolate goes away.
class EngineRegistry {
  EngineRegistry._();

  static final Set<AudioEngine> _live = <AudioEngine>{};

  static void register(AudioEngine engine) => _live.add(engine);

  static void forget(AudioEngine engine) => _live.remove(engine);

  /// Synchronously disarms every registered engine during isolate teardown.
  ///
  /// Intended for synchronous lifecycle hooks such as
  /// `AppLifecycleListener.onDetach`, where awaiting async `dispose()` cannot
  /// finish before the Dart VM deletes FFI callback trampolines.
  static void shutdownNow() {
    final engines = _live.toList(growable: false);
    _live.clear();
    for (final engine in engines) {
      if (engine is SyncShutdownEngine) {
        try {
          (engine as SyncShutdownEngine).shutdownNow();
        } catch (_) {}
      } else {
        engine.dispose().catchError((_) {});
      }
    }
  }

  /// Disposes every engine that is still registered.
  ///
  /// The set is cleared first so a re-entrant call (the player controller's
  /// own dispose, or a second exit request) does not touch them again. One
  /// engine failing to close must not keep the others open: the process is
  /// leaving either way.
  static Future<void> disposeAll() async {
    final engines = _live.toList(growable: false);
    _live.clear();
    if (engines.isEmpty) return;
    await Future.wait([
      for (final engine in engines)
        engine.dispose().catchError((_) {}),
    ]);
  }
}
