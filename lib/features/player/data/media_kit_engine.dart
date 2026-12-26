import 'dart:async';
import 'dart:ffi' as ffi;

import 'package:media_kit/ffi/ffi.dart' as mk_ffi;
import 'package:media_kit/media_kit.dart' as mk;

import 'audio_engine.dart';
import 'engine_registry.dart';
import 'equalizer_filters.dart';

/// The universal engine: libmpv with its bundled FFmpeg.
///
/// This is the engine that can open every container and codec FFmpeg knows —
/// E-AC-3/Dolby Digital Plus 5.1, ALAC, FLAC, APE, WavPack, TTA, DSD and more.
/// Dolby Atmos object metadata is decoded as its 5.1/7.1 base bed, because the
/// object renderer itself is proprietary.
///
/// The equalizer is applied through mpv's `af` filter chain, so tone controls
/// and AutoEq correction affect playback, not just the meters in the UI.
class FfmpegAudioEngine implements AudioEngine, SyncShutdownEngine {
  FfmpegAudioEngine() {
    // Closed with the rest before the Dart isolate dies; see [EngineRegistry].
    EngineRegistry.register(this);
    _subscriptions.add(_player.stream.position.listen((value) {
      _position = value;
      _emit();
    }));
    _subscriptions.add(_player.stream.duration.listen((value) {
      _duration = value;
      _emit();
    }));
    _subscriptions.add(_player.stream.playing.listen((value) {
      _playing = value;
      _emit();
    }));
    _subscriptions.add(_player.stream.buffering.listen((value) {
      _buffering = value;
      _emit();
    }));
    _subscriptions.add(_player.stream.completed.listen((value) {
      _completed = value;
      _emit();
    }));
    _subscriptions.add(_player.stream.error.listen(_errors.add));
  }

  final mk.Player _player = mk.Player(
    configuration: const mk.PlayerConfiguration(title: 'Sayuri'),
  );
  final StreamController<void> _states = StreamController<void>.broadcast();
  final StreamController<String> _errors = StreamController<String>.broadcast();
  final List<StreamSubscription<Object?>> _subscriptions = [];

  Duration _position = Duration.zero;
  Duration? _duration;
  bool _playing = false;
  bool _buffering = false;
  bool _completed = false;
  bool _loaded = false;
  bool _disposed = false;
  double _volume = 1.0;
  double _rate = 1.0;
  double _pitch = 1.0;
  EqualizerConfig _equalizer = EqualizerConfig.none;

  @override
  String get id => 'ffmpeg';

  @override
  String get displayName => 'FFmpeg (universal)';

  @override
  EngineCapabilities get capabilities => const EngineCapabilities(
        name: 'FFmpeg (universal)',
        description: 'libmpv + FFmpeg decode: plays every codec FFmpeg supports '
            '(E-AC-3/Dolby Digital Plus 5.1, ALAC, APE, WavPack, TTA, DSD). '
            'Dolby Atmos objects are decoded as their 5.1/7.1 bed.',
        formats: {
          AudioFormat.mp3,
          AudioFormat.aac,
          AudioFormat.ogg,
          AudioFormat.opus,
          AudioFormat.wav,
          AudioFormat.flac,
          AudioFormat.alac,
          AudioFormat.aiff,
          AudioFormat.ape,
          AudioFormat.wavPack,
          AudioFormat.musepack,
          AudioFormat.trueAudio,
          AudioFormat.dsd,
          AudioFormat.dst,
          AudioFormat.amr,
          AudioFormat.midi,
        },
      );

  @override
  Stream<String> get errors => _errors.stream;

  @override
  Duration get position => _position;

  @override
  Duration? get duration => _duration;

  @override
  bool get isPlaying => _playing && !_completed;

  @override
  bool get isBuffering => _buffering;

  @override
  bool get isCompleted => _completed;

  @override
  double get volume => _volume;

  @override
  Stream<void> get stateChanges => _states.stream;

  void _emit() {
    if (!_states.isClosed) _states.add(null);
  }

  /// Pushes volume, speed, pitch and the filter chain to mpv.
  ///
  /// The equalizer chain and the `scaletempo` stage are combined into one `af`
  /// chain, so pitch shifting never drops the tone controls.
  /// Waits until mpv has parsed the container and knows the duration.
  ///
  /// Without this, a caller that reads [duration] right after [load] (the
  /// scanner's duration probe) would see zero even though the file is fine.
  Future<void> _waitForDuration() async {
    if ((_duration ?? Duration.zero) > Duration.zero || _disposed) return;
    try {
      await _player.stream.duration
          .firstWhere((d) => d > Duration.zero || _disposed)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Timeout or stream closed; caller falls back to the stored duration.
    }
  }

  Future<void> _applyToneControls() async {
    final platform = _player.platform;
    if (platform is! mk.NativePlayer) {
      await _player.setRate(_rate);
      return;
    }
    final shifted = (_pitch - 1.0).abs() > 0.001;
    await platform.setProperty(
      'audio-pitch-correction',
      shifted ? 'no' : 'yes',
    );
    await platform.setProperty(
      'speed',
      (shifted ? _pitch : _rate).toStringAsFixed(6),
    );
    final chain = _equalizer.audioFilterChain(rate: _rate, pitch: _pitch);
    try {
      await platform.setProperty('af', chain ?? '');
    } catch (error) {
      _errors.add('Could not apply the equalizer: $error');
    }
  }

  @override
  Future<void> setEqualizer(EqualizerConfig config) async {
    _equalizer = config;
    if (!_loaded) return;
    await _applyToneControls();
  }

  @override
  Future<void> load(String path, {Duration? initialPosition}) async {
    _position = initialPosition ?? Duration.zero;
    _duration = null;
    _completed = false;
    _buffering = true;
    _emit();
    try {
      await _player.open(
        mk.Media(Uri.file(path).toString()),
        play: false,
      );
      if (initialPosition != null && initialPosition > Duration.zero) {
        await _player.seek(initialPosition);
      }
      await _player.setVolume(_volume * 100);
      await _waitForDuration();
      _loaded = true;
      _buffering = false;
      _emit();
    } catch (error) {
      _buffering = false;
      _errors.add('Could not open ${path.split('/').last}: $error');
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    _completed = false;
    _playing = true;
    _emit();
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _playing = false;
    _emit();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _playing = false;
    _position = Duration.zero;
    _completed = false;
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _position = position;
    _completed = false;
    _emit();
  }

  @override
  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _player.setVolume(_volume * 100);
  }

  @override
  Future<void> setSpeed(double speed) async {
    _rate = speed.clamp(0.25, 4.0);
    await _applyToneControls();
  }

  @override
  Future<void> setPitch(double pitch) async {
    _pitch = pitch.clamp(0.5, 2.0);
    await _applyToneControls();
  }

  @override
  void shutdownNow() {
    if (_disposed) return;
    _disposed = true;
    EngineRegistry.forget(this);
    final platform = _player.platform;
    if (platform is mk.NativePlayer && !platform.disposed) {
      final ctx = platform.ctx;
      if (ctx != ffi.nullptr) {
        // Clear libmpv's wakeup callback synchronously before the Dart VM
        // tears down FFI callback trampolines (media-kit#1477), then ask mpv
        // to quit without awaiting an async command reply.
        platform.mpv.mpv_set_wakeup_callback(ctx, ffi.nullptr, ffi.nullptr);
        final cmd = mk_ffi.StringUtf8Pointer('quit').toNativeUtf8();
        try {
          platform.mpv.mpv_command_string(ctx, cmd.cast());
        } finally {
          mk_ffi.calloc.free(cmd);
        }
      }
    }
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_states.close());
    unawaited(_errors.close());
  }

  @override
  Future<void> dispose() async {
    // The exit path and the controller may both dispose the same engine.
    if (_disposed) return;
    _disposed = true;
    EngineRegistry.forget(this);
    final playerDispose = _player.dispose();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _states.close();
    await _errors.close();
    await playerDispose;
  }
}
