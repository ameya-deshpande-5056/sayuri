import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/audio_engine.dart';
import 'package:sayuri/features/player/data/equalizer_filters.dart';
import 'package:sayuri/features/player/data/system_audio_engine.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SystemAudioEngine exposes capabilities and rejects unsupported formats',
      () async {
    final engine = SystemAudioEngine();
    addTearDown(engine.dispose);

    expect(engine.id, 'system');
    expect(engine.displayName, 'System player');
    expect(engine.capabilities.supports('/music/track.mp3'), isTrue);
    expect(engine.capabilities.supports('/music/track.flac'), isTrue);
    expect(engine.capabilities.supports('/music/track.ape'), isFalse);
    expect(engine.capabilities.supports('/music/track.dsf'), isFalse);
    expect(engine.position, Duration.zero);
    expect(engine.duration, isNull);
    expect(engine.isPlaying, isFalse);
    expect(engine.isBuffering, isFalse);
    expect(engine.isCompleted, isFalse);
    expect(engine.errors, isA<Stream<String>>());
    expect(engine.stateChanges, isA<Stream<void>>());

    // setEqualizer is a documented no-op on the system engine.
    await engine.setEqualizer(EqualizerConfig.none);

    await expectLater(
      engine.load('/music/track.ape'),
      throwsA(isA<UnsupportedFormatException>()),
    );
  });

  test('SystemAudioEngine dispose is idempotent', () async {
    final engine = SystemAudioEngine();
    await engine.dispose();
    await engine.dispose();
  });
}
