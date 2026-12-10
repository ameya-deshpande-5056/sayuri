import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../equalizer/data/equalizer.dart';
import 'audio_engine.dart';
import 'crossfade.dart';
import 'equalizer_filters.dart';
import 'media_kit_engine.dart';
import 'queue.dart';
import 'replay_gain.dart';
import 'system_audio_engine.dart';

/// Injected in `main()` after the database is opened.
final databaseProvider = Provider<SayuriDatabase>(
  (ref) => throw UnimplementedError('databaseProvider must be overridden'),
);

/// Bumped whenever a play event is written, so recommendation rows refresh.
final playHistoryRevisionProvider = StateProvider<int>((ref) => 0);

/// A description of where playback was started from, shown as the sheet subtitle.
class PlaybackSource {
  const PlaybackSource(this.label, {this.icon = 'library'});
  final String label;
  final String icon;

  static const library = PlaybackSource('Library');
  static const shuffle = PlaybackSource('Shuffled library');
  static const favorites = PlaybackSource('Favourites');
}

/// The complete, immutable player snapshot rendered by the UI.
class PlayerState {
  const PlayerState({
    required this.queue,
    required this.playing,
    required this.buffering,
    required this.position,
    required this.duration,
    required this.source,
    this.error,
    this.sleepRemaining,
    this.sleepFinishesTrack = false,
    this.crossfading = false,
    this.volume = 1.0,
  });

  static final empty = PlayerState(
    queue: PlayQueue.empty(),
    playing: false,
    buffering: false,
    position: Duration.zero,
    duration: Duration.zero,
    source: PlaybackSource.library,
  );

  final PlayQueue queue;
  final bool playing;
  final bool buffering;
  final Duration position;
  final Duration duration;
  final PlaybackSource source;
  final String? error;
  final Duration? sleepRemaining;
  final bool sleepFinishesTrack;

  /// True while two decoders are overlapping for a crossfade.
  final bool crossfading;

  /// Current user playback volume in `[0.0, 1.0]`.
  final double volume;

  Song? get current => queue.current;
  RepeatMode get repeat => queue.repeat;
  ShuffleMode get shuffle => queue.shuffle;
  bool get hasSong => current != null;

  double get progress {
    if (duration <= Duration.zero) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  PlayerState copyWith({
    PlayQueue? queue,
    bool? playing,
    bool? buffering,
    Duration? position,
    Duration? duration,
    PlaybackSource? source,
    String? error,
    bool clearError = false,
    Duration? sleepRemaining,
    bool clearSleep = false,
    bool? sleepFinishesTrack,
    bool? crossfading,
    double? volume,
  }) =>
      PlayerState(
        queue: queue ?? this.queue,
        playing: playing ?? this.playing,
        buffering: buffering ?? this.buffering,
        position: position ?? this.position,
        duration: duration ?? this.duration,
        source: source ?? this.source,
        error: clearError ? null : (error ?? this.error),
        sleepRemaining: clearSleep ? null : (sleepRemaining ?? this.sleepRemaining),
        sleepFinishesTrack: sleepFinishesTrack ?? this.sleepFinishesTrack,
        crossfading: crossfading ?? this.crossfading,
        volume: volume ?? this.volume,
      );
}

/// Coordinates the engine, the queue, ReplayGain, crossfade and the sleep timer.
/// Pitch to send to the engine: with Oto's `lockPitchToSpeed` the pitch tracks
/// the speed control, otherwise the two sliders are independent (G41).
double effectivePitch({
  required bool lockPitchToSpeed,
  required double speed,
  required double pitch,
}) =>
    lockPitchToSpeed ? speed : pitch;

/// Pause/resume fade (G9): the eased volume for a ramp that starts at [from]
/// and reaches [to] after [durationMs]. The curve is the ease-in-out the
/// controller's timer applies, expressed as a pure function so it can be
/// tested without a decoder or a real clock.
double fadeVolumeAt({
  required int elapsedMs,
  required int durationMs,
  required double from,
  required double to,
}) {
  if (durationMs <= 0 || elapsedMs >= durationMs) return to;
  final t = (elapsedMs / durationMs).clamp(0.0, 1.0);
  final eased = t < 0.5 ? 2 * t * t : 1 - math.pow(-2 * t + 2, 2) / 2;
  return (from + (to - from) * eased).clamp(0.0, 1.0);
}

class PlayerController extends StateNotifier<PlayerState> {
  PlayerController(this._ref)
      : _db = _ref.read(databaseProvider),
        _settings = _ref.read(settingsProvider),
        super(PlayerState.empty) {
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _onTick());
  }

  final Ref _ref;
  final SayuriDatabase _db;
  /// Created lazily, so the app shell (and tests) never pay for a decoder
  /// until something actually plays.
  AudioEngine? _engineInstance;
  StreamSubscription<void>? _engineSubscription;
  StreamSubscription<String>? _errorSubscription;
  late Timer _ticker;

  AudioEngine get _engine => _engineInstance ?? _bootEngine();

  AudioEngine _bootEngine() {
    final created = _createEngine(_settings);
    _engineInstance = created;
    _engineSubscription = created.stateChanges.listen((_) => _syncFromEngine());
    _errorSubscription = created.errors.listen(_reportError);
    return created;
  }
  AppSettings _settings;

  final List<Song> _history = [];
  Song? _loaded;
  bool _completionHandled = false;
  bool _wantPlaying = false;
  bool _advancing = false;
  bool _crossfadeStarting = false;
  double _userVolume = 1.0;

  /// The second decoder used for a true overlap crossfade. Both decks play at
  /// once while the fade runs; the incoming deck becomes the primary when the
  /// outgoing one ends.
  AudioEngine? _incoming;
  Song? _incomingSong;
  Duration _crossfadeWindow = Duration.zero;
  bool _crossfading = false;
  DateTime? _sleepDeadline;
  bool _sleepFinishTrack = false;
  bool _pauseAfterTrack = false;

  /// Pause/resume fade (G9): ramping volume on pause and resume so a track
  /// doesn't hard-cut. Configurable in settings via [AppSettings.fadeDurationMs].
  Timer? _fadeTimer;
  Completer<void>? _fadeCompleter;
  double _targetVolume = 1.0;

  AudioEngine get engine => _engine;

  double get userVolume => _userVolume;

  /// Whether both decks are playing during a crossfade (used by tests).
  bool get crossfadeActive => _crossfading;

  /// The outgoing deck's position during a crossfade (used by tests).
  Duration? get crossfadeOutPosition =>
      _crossfading ? _engineInstance?.position : null;

  /// The incoming deck's position during a crossfade (used by tests).
  Duration? get crossfadeInPosition =>
      _crossfading ? _incoming?.position : null;

  static AudioEngine _createEngine(AppSettings settings) =>
      settings.engine == PlaybackEngine.ffmpeg
          ? FfmpegAudioEngine()
          : SystemAudioEngine();

  void applySettings(AppSettings settings) {
    final engineChanged = settings.engine != _settings.engine;
    _settings = settings;
    final engine = _engineInstance;
    if (engineChanged) {
      if (engine == null) return;
      final wasPlaying = state.playing;
      final position = state.position;
      _replaceEngine(_createEngine(settings));
      if (wasPlaying && _loaded != null) {
        _load(_loaded!, initialPosition: position).then((_) => _engine.play());
      }
      return;
    }
    if (engine == null) return;
    engine.setSpeed(settings.speed);
    engine.setPitch(_effectivePitch);
    _pushEqualizer();
  }

  /// The pitch the engine should apply.
  ///
  /// With "lock pitch to speed" on (G41) the pitch tracks the speed slider, so
  /// slowing a track down lowers it like a turntable instead of preserving the
  /// key; otherwise the two controls stay independent.
  double get _effectivePitch =>
      effectivePitch(
        lockPitchToSpeed: _settings.lockPitchToSpeed,
        speed: _settings.speed,
        pitch: _settings.pitch,
      );

  void _replaceEngine(AudioEngine next) {
    unawaited(_cancelCrossfade());
    _engineSubscription?.cancel();
    _errorSubscription?.cancel();
    _engineInstance?.dispose();
    _engineInstance = next;
    _engineSubscription = next.stateChanges.listen((_) => _syncFromEngine());
    _errorSubscription = next.errors.listen(_reportError);
  }

  /// Snapshots the equalizer settings and applies them to the live engine.
  Future<void> _pushEqualizer() async {
    try {
      await _engine.setEqualizer(_equalizerConfig());
    } catch (_) {
      // An engine without tone controls must never break playback.
    }
  }

  EqualizerConfig _equalizerConfig() {
    final bands = EqBandCount.fromBands(_settings.equalizerBands);
    final frequencies = EqBands.forCount(bands);
    final gains = _settings.equalizerGains.take(frequencies.length).toList();
    final boost = BoostSettings(
      bassBoost: _settings.bassBoost,
      virtualizer: _settings.virtualizer,
    );
    // AutoEq's preamp only feeds the tone chain while ReplayGain is off, so the
    // two headroom corrections never stack.
    final preamp = _settings.replayGainMode == ReplayGainMode.off
        ? _settings.preampDb
        : 0.0;
    return EqualizerConfig(
      enabled: _settings.equalizerEnabled,
      frequencies: frequencies,
      gains: gains,
      bassBoostDb: boost.bassShelfDb,
      virtualizerStrength: boost.virtualizerStrength,
      preampDb: preamp,
      volumeBoostDb: _settings.volumeBoostDb,
      reverb: _settings.reverbPreset,
    );
  }

  // -------------------------------------------------------------- playback --

  Future<void> playQueue(
    List<Song> songs, {
    int index = 0,
    PlaybackSource source = PlaybackSource.library,
    ShuffleMode shuffle = ShuffleMode.off,
    RepeatMode repeat = RepeatMode.off,
  }) async {
    if (songs.isEmpty) return;
    await _cancelCrossfade();
    _cancelFade();
    _history.clear();
    // "Keep shuffle" (G40): starting a new queue keeps the mode the listener
    // already chose instead of silently snapping back to sequential play.
    final effectiveShuffle = shuffle == ShuffleMode.off &&
            _settings.keepShuffle &&
            state.shuffle != ShuffleMode.off
        ? state.shuffle
        : shuffle;
    final queue = PlayQueue.start(
      songs,
      index: index,
      repeat: repeat,
      shuffle: effectiveShuffle,
    );
    _wantPlaying = true;
    state = state.copyWith(
      queue: queue,
      source: source,
      position: Duration.zero,
      duration: queue.current?.duration ?? Duration.zero,
      playing: true,
      clearError: true,
    );
    await _load(queue.current!);
    if (!_wantPlaying || _disposed) return;
    await _engine.play();
    if (mounted) state = state.copyWith(playing: _wantPlaying);
  }

  Future<void> playSong(
    Song song, {
    List<Song>? context,
    PlaybackSource source = PlaybackSource.library,
  }) async {
    final songs = context ?? [song];
    final index = songs.indexWhere((s) => s.id == song.id);
    await playQueue(
      songs,
      index: index < 0 ? 0 : index,
      source: source,
      shuffle: state.shuffle,
      repeat: state.repeat,
    );
  }

  Future<void> toggle() async {
    if (!state.hasSong) return;
    if (state.playing) {
      await pause();
    } else {
      await resume();
    }
  }

  Future<void> resume() async {
    if (!state.hasSong) return;
    _cancelFade();
    _wantPlaying = true;
    if (_engine.isCompleted) {
      await _engine.seek(Duration.zero);
    }
    state = state.copyWith(playing: true);
    // Pause/resume fade (G9): ramp volume up from a low value so a track
    // doesn't hard-cut when resuming.
    if (_settings.fadeDurationMs > 0) {
      await _engine.setVolume(0.0);
      await _engine.play();
      _targetVolume = _computeVolumeForCurrent();
      await _fadeTimerRamp(_settings.fadeDurationMs, _targetVolume);
    } else {
      await _applyVolume();
      await _engine.play();
    }
  }

  Future<void> pause() async {
    if (_crossfading || _crossfadeStarting) await _cancelCrossfade();
    _wantPlaying = false;
    state = state.copyWith(playing: false);
    // Pause/resume fade (G9): ramp volume down so a track doesn't hard-cut.
    if (_settings.fadeDurationMs > 0) {
      _targetVolume = _computeVolumeForCurrent();
      await _fadeTimerRamp(_settings.fadeDurationMs, 0.0);
    } else {
      _cancelFade();
      await _engineInstance?.setVolume(0.0);
    }
    if (!_wantPlaying && _engineInstance != null) {
      await _engineInstance!.pause();
    }
    _recordListen(completed: false);
  }

  Future<void> seek(Duration position) async {
    await _engine.seek(position);
    state = state.copyWith(position: position);
  }

  Future<void> skipToNext({bool automatic = false}) async {
    await _cancelCrossfade();
    _cancelFade();
    final current = state.queue.current;
    if (current != null && automatic && state.repeat == RepeatMode.one) {
      await _engine.seek(Duration.zero);
      await _engine.play();
      return;
    }
    _recordListen(completed: automatic);
    final next = state.queue.advance(automatic: automatic);
    if (next == null || !next.hasCurrent) {
      if (current != null) _history.add(current);
      _wantPlaying = false;
      await _engineInstance?.pause();
      state = state.copyWith(playing: false, position: Duration.zero);
      return;
    }
    if (current != null) _history.add(current);
    _wantPlaying = true;
    state = state.copyWith(queue: next, position: Duration.zero, playing: true);
    await _load(next.current!);
    if (!_wantPlaying || _disposed) return;
    await _engine.play();
    if (mounted) state = state.copyWith(playing: _wantPlaying);
  }

  Future<void> skipToPrevious({bool restartIfNearStart = true}) async {
    await _cancelCrossfade();
    _cancelFade();
    if (state.position > const Duration(seconds: 3) || !state.queue.hasPrevious) {
      if (restartIfNearStart || !state.queue.hasPrevious) {
        await seek(Duration.zero);
        return;
      }
    }
    final previous = state.queue.rewind();
    if (previous == null || !previous.hasCurrent) {
      await seek(Duration.zero);
      return;
    }
    final current = state.queue.current;
    if (current != null) await _db.recordSkip(current.id);
    _wantPlaying = true;
    state = state.copyWith(queue: previous, position: Duration.zero, playing: true);
    await _load(previous.current!);
    if (!_wantPlaying || _disposed) return;
    await _engine.play();
    if (mounted) state = state.copyWith(playing: _wantPlaying);
  }

  void setRepeat(RepeatMode mode) {
    state = state.copyWith(queue: state.queue.setRepeat(mode));
  }

  void setShuffle(ShuffleMode mode) {
    state = state.copyWith(queue: state.queue.setShuffle(mode));
  }

  Future<void> jumpToIndex(int index) async {
    await _cancelCrossfade();
    _cancelFade();
    final queue = state.queue.jumpTo(index);
    if (!queue.hasCurrent) return;
    _wantPlaying = true;
    state = state.copyWith(queue: queue, position: Duration.zero, playing: true);
    await _load(queue.current!);
    if (!_wantPlaying || _disposed) return;
    await _engine.play();
    if (mounted) state = state.copyWith(playing: _wantPlaying);
  }

  void reorderUpcoming(int oldIndex, int newIndex) {
    state = state.copyWith(queue: state.queue.reorder(oldIndex, newIndex));
  }

  Future<void> removeFromQueue(int index) async {
    await _cancelCrossfade();
    final wasCurrent = index == state.queue.index;
    final next = state.queue.removeAt(index);
    state = state.copyWith(queue: next);
    if (wasCurrent) {
      if (next.hasCurrent) {
        await _load(next.current!);
        if (_wantPlaying && !_disposed) {
          await _engine.play();
        }
      } else {
        _wantPlaying = false;
        await _engineInstance?.pause();
        state = state.copyWith(playing: false);
        await _releaseEngine();
      }
    }
  }

  void addToQueue(List<Song> songs, {bool next = false}) {
    if (songs.isEmpty) return;
    state = state.copyWith(
      queue: next ? state.queue.addNext(songs) : state.queue.appendAll(songs),
    );
  }

  Future<void> jumpToCurrent() async {
    if (state.queue.hasCurrent) {
      await _load(state.queue.current!, initialPosition: state.position);
    }
  }

  Future<void> clearQueue() async {
    await _cancelCrossfade();
    _cancelFade();
    _wantPlaying = false;
    await _engineInstance?.stop();
    state = PlayerState.empty.copyWith(source: state.source);
    // Nothing is loaded now, so no decoder needs to stay alive. Leaving one
    // running is what lets libmpv outlive the isolate on Android exit.
    await _releaseEngine();
  }

  /// Refreshes queued [Song] metadata (such as [Song.isFavorite] or edited tags)
  /// from the database and drops songs that were deleted or blacklisted.
  Future<void> refreshQueueFromDatabase() async {
    if (_disposed || !mounted || state.queue.isEmpty) return;
    final ids = state.queue.songs.map((s) => s.id).toSet().toList();
    final fresh = await _db.songsByIds(ids);
    if (_disposed || !mounted) return;
    final byId = {for (final s in fresh) s.id: s};
    final previousCurrentId = state.current?.id;
    final updatedQueue = state.queue.refreshSongs(byId);
    if (updatedQueue.isEmpty) {
      await clearQueue();
      return;
    }
    state = state.copyWith(queue: updatedQueue);
    final nextCurrent = updatedQueue.current;
    if (previousCurrentId != null &&
        nextCurrent != null &&
        nextCurrent.id != previousCurrentId) {
      await _load(nextCurrent);
      if (_wantPlaying && !_disposed) {
        await _engine.play();
      }
    }
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 1.0);
    if (Platform.isAndroid) {
      state = state.copyWith(volume: clamped);
      try {
        await const MethodChannel('com.sayuri/playback')
            .invokeMethod<void>('setSystemVolume', {'volume': clamped});
        if (_userVolume != 1.0) {
          _userVolume = 1.0;
          await _applyVolume();
        }
        return;
      } on MissingPluginException {
        // Fall back to engine volume if the native channel is unavailable.
      }
    }
    _userVolume = clamped;
    state = state.copyWith(volume: clamped);
    await _applyVolume();
  }

  /// Updates the displayed slider value to match Android's hardware media
  /// volume without altering the decoder's internal gain.
  void syncSystemVolume(double volume) {
    state = state.copyWith(volume: volume.clamp(0.0, 1.0));
  }

  // ------------------------------------------------------- sleep timer --

  void startSleepTimer(Duration duration, {bool finishCurrentTrack = false}) {
    _sleepDeadline = DateTime.now().add(duration);
    _sleepFinishTrack = finishCurrentTrack;
    _pauseAfterTrack = false;
    state = state.copyWith(
      sleepRemaining: duration,
      sleepFinishesTrack: finishCurrentTrack,
    );
  }

  void cancelSleepTimer() {
    _sleepDeadline = null;
    _pauseAfterTrack = false;
    state = state.copyWith(clearSleep: true);
  }

  // --------------------------------------------------------------- engine --

  Future<void> _load(Song song, {Duration? initialPosition}) async {
    await _cancelCrossfade();
    _loaded = song;
    _completionHandled = false;
    try {
      await _engine.load(song.path, initialPosition: initialPosition);
    } on UnsupportedFormatException catch (error) {
      _reportError(error.toString());
      return;
    } catch (error) {
      // A file the platform player believed it supported (for example E-AC-3
      // audio inside an `.m4a`) still needs the universal decoder.
      if (_engine is SystemAudioEngine) {
        _replaceEngine(FfmpegAudioEngine());
        try {
          await _engine.load(song.path, initialPosition: initialPosition);
        } catch (fallbackError) {
          _reportError('Could not play "${song.title}": $fallbackError');
          return;
        }
      } else {
        _reportError('Could not play "${song.title}": $error');
        return;
      }
    }
    await _engine.setSpeed(_settings.speed);
    await _engine.setPitch(_effectivePitch);
    await _pushEqualizer();
    await _applyVolume();
    state = state.copyWith(
      duration: _engine.duration ?? song.duration,
      position: initialPosition ?? Duration.zero,
      clearError: true,
    );
  }

  Future<void> _applyVolume() async {
    final current = state.current;
    final engine = _engineInstance;
    // Nothing is loaded: do not boot a decoder just to set its volume. The
    // next load applies the level, and an engine left alive with no song would
    // also be one the exit path has to find.
    if (engine == null) return;
    if (current == null) {
      await engine.setVolume(_userVolume);
      return;
    }
    final volume = ReplayGain.volumeFor(
      current,
      mode: _settings.replayGainMode,
      preampDb: _settings.preampDb,
      preampWhenMissingDb: _settings.replayGainPreampMissingDb,
      volume: _userVolume,
    );
    await engine.setVolume(volume);
  }

  void _syncFromEngine() {
    if (!mounted) return;
    final engine = _engineInstance;
    if (engine == null) return;
    state = state.copyWith(
      buffering: engine.isBuffering,
      playing: _wantPlaying && !engine.isCompleted,
    );
  }

  void _reportError(String message) {
    if (!mounted) return;
    _wantPlaying = false;
    state = state.copyWith(error: message, playing: false);
  }

  // ----------------------------------------------------------------- tick --

  void _onTick() {
    if (!mounted || _advancing) return;
    final current = state.current;
    if (current == null) return;

    final engine = _engineInstance;
    final position = engine?.position ?? state.position;
    final duration = engine?.duration ?? state.duration;
    var next = state.copyWith(position: position, duration: duration);

    final sleepRemaining = _sleepDeadline?.difference(DateTime.now());
    if (sleepRemaining != null) {
      if (sleepRemaining.isNegative || sleepRemaining == Duration.zero) {
        _onSleepTimerExpired();
      } else {
        next = next.copyWith(sleepRemaining: sleepRemaining);
      }
    }

    if (engine != null &&
        engine.isCompleted &&
        !_completionHandled &&
        !_crossfading) {
      _completionHandled = true;
      if (_pauseAfterTrack) {
        _pauseAfterTrack = false;
        _wantPlaying = false;
        _recordListen(completed: true);
        _engine.pause();
        state = next.copyWith(playing: false, position: Duration.zero);
        cancelSleepTimer();
        return;
      }
      unawaited(_advanceAfterCompletion());
      return;
    }

    _scheduleCrossfade(position, duration);
    state = next;
  }

  void _onSleepTimerExpired() {
    _sleepDeadline = null;
    state = state.copyWith(clearSleep: true);
    if (_sleepFinishTrack) {
      _pauseAfterTrack = true;
      return;
    }
    _wantPlaying = false;
    _engineInstance?.pause();
    state = state.copyWith(playing: false);
  }

  Future<void> _advanceAfterCompletion() async {
    if (_advancing) return;
    _advancing = true;
    try {
      _recordListen(completed: true);
      final advanced = state.queue.advance(automatic: true);
      if (advanced == null || !advanced.hasCurrent) {
        _wantPlaying = false;
        await _engineInstance?.pause();
        state = state.copyWith(playing: false, position: Duration.zero);
        if (_settings.gapless) {
          state = state.copyWith(queue: state.queue);
        }
        return;
      }
      _wantPlaying = true;
      state = state.copyWith(queue: advanced, position: Duration.zero, playing: true);
      await _load(advanced.current!);
      if (!_wantPlaying || _disposed) return;
      await _engine.play();
      if (mounted) state = state.copyWith(playing: _wantPlaying);
    } finally {
      _advancing = false;
    }
  }

  /// Starts or advances a true dual-deck crossfade near the end of the track.
  void _scheduleCrossfade(Duration position, Duration duration) {
    if (_crossfading) {
      unawaited(_updateCrossfade(position, duration));
      return;
    }
    if (_crossfadeStarting || !_wantPlaying) return;
    if (_settings.crossfadeMs <= 0 || duration <= Duration.zero) return;
    if (state.repeat == RepeatMode.one) return;
    final fade = Duration(milliseconds: _settings.crossfadeMs);
    if (duration - position > fade) return;
    final next = state.queue.nextSong;
    final current = state.current;
    if (next == null || current == null || next.id == current.id) return;
    unawaited(_beginCrossfade(next, fade));
  }

  Future<void> _beginCrossfade(Song song, Duration fade) async {
    if (_crossfading || _crossfadeStarting) return;
    _crossfadeStarting = true;
    final incoming = _createEngine(_settings);
    try {
      await incoming.load(song.path);
      if (_disposed || !_crossfadeStarting || !_wantPlaying) {
        await incoming.dispose();
        return;
      }
      await incoming.setSpeed(_settings.speed);
      await incoming.setPitch(_effectivePitch);
      await incoming.setEqualizer(_equalizerConfig());
      await incoming.setVolume(0);
      await incoming.play();
      if (_disposed || !mounted || !_crossfadeStarting || !_wantPlaying) {
        await incoming.dispose();
        return;
      }
      _incoming = incoming;
      _incomingSong = song;
      _crossfadeWindow = fade;
      _crossfading = true;
      state = state.copyWith(crossfading: true);
    } catch (_) {
      await incoming.dispose();
    } finally {
      _crossfadeStarting = false;
    }
  }

  Future<void> _updateCrossfade(Duration position, Duration duration) async {
    final incoming = _incoming;
    final current = state.current;
    if (incoming == null || current == null || _incomingSong == null) return;
    final remaining = duration - position;
    final elapsed = _crossfadeWindow - remaining;
    final currentVolume = ReplayGain.volumeFor(
      current,
      mode: _settings.replayGainMode,
      preampDb: _settings.preampDb,
      preampWhenMissingDb: _settings.replayGainPreampMissingDb,
      volume: _userVolume,
    );
    final incomingVolume = ReplayGain.volumeFor(
      _incomingSong!,
      mode: _settings.replayGainMode,
      preampDb: _settings.preampDb,
      preampWhenMissingDb: _settings.replayGainPreampMissingDb,
      volume: _userVolume,
    );
    await _engine.setVolume(
      (currentVolume * Crossfade.fadeOut(elapsed, _crossfadeWindow))
          .clamp(0.0, 1.0),
    );
    await incoming.setVolume(
      (incomingVolume * Crossfade.fadeIn(elapsed, _crossfadeWindow))
          .clamp(0.0, 1.0),
    );
    if (remaining <= Duration.zero || _engine.isCompleted) {
      await _finishCrossfade();
    }
  }

  /// Promotes the incoming deck to primary and advances the queue.
  Future<void> _finishCrossfade() async {
    final incoming = _incoming;
    final song = _incomingSong;
    if (incoming == null || song == null) return;
    _incoming = null;
    _incomingSong = null;
    _crossfading = false;
    _completionHandled = false;
    _recordListen(completed: true);
    final queue =
        state.queue.advance(automatic: true) ?? state.queue.jumpToSong(song.id);
    await _engineSubscription?.cancel();
    await _errorSubscription?.cancel();
    await _engineInstance?.dispose();
    _engineInstance = incoming;
    _engineSubscription = incoming.stateChanges.listen((_) => _syncFromEngine());
    _errorSubscription = incoming.errors.listen(_reportError);
    await _engine.setSpeed(_settings.speed);
    await _engine.setPitch(_effectivePitch);
    await _pushEqualizer();
    await _applyVolume();
    if (!mounted) return;
    state = state.copyWith(
      queue: queue,
      position: Duration.zero,
      duration: incoming.duration ?? song.duration,
      playing: true,
      crossfading: false,
    );
  }

  /// Drops the incoming deck (user skipped, paused or changed the queue).
  Future<void> _cancelCrossfade() async {
    _crossfadeStarting = false;
    final incoming = _incoming;
    _incoming = null;
    _incomingSong = null;
    _crossfading = false;
    _crossfadeWindow = Duration.zero;
    if (incoming != null) await incoming.dispose();
    if (!mounted) return;
    if (state.crossfading) state = state.copyWith(crossfading: false);
    if (incoming != null) await _applyVolume();
  }

  void _recordListen({required bool completed}) {
    final current = _loaded;
    if (current == null) return;
    final listened = state.position;
    final duration = state.duration;
    final threshold = Duration(
      milliseconds: (duration.inMilliseconds * 0.25).round(),
    );
    if (listened < const Duration(seconds: 5) && !completed) return;
    if (!completed && duration > Duration.zero && listened < threshold) return;
    _db
        .recordPlay(current.id, listened: listened, completed: completed)
        .catchError((_) {})
        .whenComplete(() {
      if (mounted) {
        _ref.read(playHistoryRevisionProvider.notifier).state++;
      }
    });
  }

  /// Computes the volume for the current track including ReplayGain.
  double _computeVolumeForCurrent() {
    final current = state.current;
    if (current == null) return _userVolume;
    return ReplayGain.volumeFor(
      current,
      mode: _settings.replayGainMode,
      preampDb: _settings.preampDb,
      preampWhenMissingDb: _settings.replayGainPreampMissingDb,
      volume: _userVolume,
    );
  }

  void _cancelFade() {
    _fadeTimer?.cancel();
    _fadeTimer = null;
    final pending = _fadeCompleter;
    _fadeCompleter = null;
    if (pending != null && !pending.isCompleted) {
      pending.complete();
    }
  }

  /// Ramps the engine volume over [durationMs] to [target]. Cancels any
  /// in-flight fade and completes when the ramp finishes or is cancelled.
  Future<void> _fadeTimerRamp(int durationMs, double target) {
    _cancelFade();
    if (durationMs <= 0) {
      _engineInstance?.setVolume(target);
      _targetVolume = target;
      return Future.value();
    }
    final completer = Completer<void>();
    _fadeCompleter = completer;
    final start = DateTime.now();
    final startVol =
        _engineInstance?.volume ?? (target > 0 ? 1.0 : 0.0);
    final currentVol = (target > 0) ? 0.0 : startVol;

    _fadeTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      if (_disposed) {
        _cancelFade();
        return;
      }
      final elapsed = DateTime.now().difference(start).inMilliseconds;
      if (elapsed >= durationMs) {
        _engineInstance?.setVolume(target);
        _targetVolume = target;
        _cancelFade();
        return;
      }
      _engineInstance?.setVolume(
        fadeVolumeAt(
          elapsedMs: elapsed,
          durationMs: durationMs,
          from: currentVol,
          to: target,
        ),
      );
    });
    return completer.future;
  }

  bool _disposed = false;

  /// Closes the decoder and forgets it, so the next playback boots a fresh
  /// one. Callers that empty the queue use this to keep "no current song"
  /// meaning "no native player", which is what the exit path relies on.
  Future<void> _releaseEngine() async {
    _cancelFade();
    final engine = _engineInstance;
    _engineInstance = null;
    await _engineSubscription?.cancel();
    _engineSubscription = null;
    await _errorSubscription?.cancel();
    _errorSubscription = null;
    if (engine != null) await engine.dispose();
  }

  /// Closes the decoders. Idempotent: the exit path and the provider's
  /// `onDispose` can both call it.
  Future<void> disposeController() async {
    if (_disposed) return;
    _disposed = true;
    _ticker.cancel();
    _cancelFade();
    _crossfadeStarting = false;
    await _incoming?.dispose();
    _incoming = null;
    await _releaseEngine();
  }
}

final playerControllerProvider =
    StateNotifierProvider<PlayerController, PlayerState>((ref) {
  final controller = PlayerController(ref);
  ref.listen<AppSettings>(settingsProvider, (previous, next) {
    controller.applySettings(next);
  });
  ref.onDispose(controller.disposeController);
  return controller;
});
