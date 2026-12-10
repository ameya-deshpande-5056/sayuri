import 'dart:async';

import 'package:just_audio/just_audio.dart';

import 'audio_engine.dart';
import 'engine_registry.dart';
import 'equalizer_filters.dart';

/// The low-latency engine: delegates to the platform player (ExoPlayer on
/// Android through `just_audio`), so gapless playback, audio focus and media
/// buttons are handled by the OS.
class SystemAudioEngine implements AudioEngine {
  SystemAudioEngine() {
    // Closed with the rest before the Dart isolate dies; see [EngineRegistry].
    EngineRegistry.register(this);
    _subscriptions.add(_player.playbackEventStream.listen(
      (_) => _stateController.add(null),
      onError: (Object error, StackTrace stack) {
        _errorController.add(error.toString());
      },
    ));
    _subscriptions.add(_player.playerStateStream.listen(
      (_) => _stateController.add(null),
    ));
    _subscriptions.add(_player.positionStream.listen(
      (_) => _stateController.add(null),
    ));
  }

  final AudioPlayer _player = AudioPlayer();
  final StreamController<void> _stateController = StreamController<void>.broadcast();
  final StreamController<String> _errorController = StreamController<String>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];
  bool _disposed = false;

  @override
  String get id => 'system';

  @override
  String get displayName => 'System player';

  @override
  EngineCapabilities get capabilities => const EngineCapabilities(
        name: 'System player',
        description: 'Hardware-accelerated decoding with the lowest latency '
            'and the best battery behaviour.',
        formats: {
          AudioFormat.mp3,
          AudioFormat.aac,
          AudioFormat.ogg,
          AudioFormat.opus,
          AudioFormat.wav,
          AudioFormat.flac,
          AudioFormat.alac,
          AudioFormat.aiff,
          AudioFormat.amr,
          AudioFormat.midi,
        },
      );

  /// Errors raised by the underlying player, for the UI to surface.
  @override
  Stream<String> get errors => _errorController.stream;

  @override
  Duration get position => _player.position;

  @override
  Duration? get duration => _player.duration;

  @override
  bool get isPlaying => _player.playing;

  @override
  bool get isBuffering => _player.processingState == ProcessingState.loading ||
      _player.processingState == ProcessingState.buffering;

  @override
  bool get isCompleted => _player.processingState == ProcessingState.completed;

  @override
  double get volume => _player.volume;

  @override
  Stream<void> get stateChanges => _stateController.stream;

  @override
  Future<void> load(String path, {Duration? initialPosition}) async {
    if (!capabilities.supports(path)) {
      throw UnsupportedFormatException(path, displayName);
    }
    try {
      await _player.setAudioSource(AudioSource.file(path));
      if (initialPosition != null && initialPosition > Duration.zero) {
        await _player.seek(initialPosition);
      }
      _stateController.add(null);
    } on PlayerInterruptedException {
      // A newer load superseded this one; nothing to do.
    } catch (error) {
      _errorController.add('Could not open ${path.split('/').last}: $error');
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    // just_audio's play() future completes only when playback pauses/ends.
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    await _player.pause();
    await _player.seek(Duration.zero);
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setVolume(double volume) =>
      _player.setVolume(volume.clamp(0.0, 1.0));

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed.clamp(0.5, 3.0));

  @override
  Future<void> setPitch(double pitch) => _player.setPitch(pitch.clamp(0.5, 2.0));

  /// The platform player has no effect chain; tone controls live in the
  /// FFmpeg engine, which is the default and is always available where the
  /// full decoder is needed.
  @override
  Future<void> setEqualizer(EqualizerConfig config) async {}

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    EngineRegistry.forget(this);
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _stateController.close();
    await _errorController.close();
    await _player.dispose();
  }
}
