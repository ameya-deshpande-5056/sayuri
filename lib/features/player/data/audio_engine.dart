/// The playback engine contract shared by the system and universal pipelines.
library;

import 'dart:async';

import 'equalizer_filters.dart';

/// A media container Sayuri can hand to an engine.
///
/// [native] formats are decoded by the platform player; [extended] formats
/// need the universal libmpv/FFmpeg engine, which the system engine cannot
/// open. An E-AC-3 stream inside `.m4a` is a real-world case where the
/// extension looks native but the codec needs the universal engine.
enum AudioFormat {
  mp3('MP3', 'mp3', native: true),
  aac('AAC', 'aac/m4a', native: true),
  ogg('OGG Vorbis', 'ogg/oga', native: true),
  opus('Opus', 'opus', native: true),
  wav('WAV', 'wav', native: true),
  flac('FLAC', 'flac', native: true),
  alac('ALAC', 'm4a', native: true),
  aiff('AIFF', 'aiff', native: true),
  ape('Monkey\'s Audio', 'ape', native: false),
  wavPack('WavPack', 'wv', native: false),
  musepack('Musepack', 'mpc', native: false),
  trueAudio('True Audio', 'tta', native: false),
  dsd('DSD / DSF', 'dsf', native: false),
  dst('DST', 'dff', native: false),
  amr('AMR', 'amr', native: true),
  midi('MIDI', 'mid', native: true);

  const AudioFormat(this.label, this.extensions, {required this.native});

  final String label;
  final String extensions;
  final bool native;

  static const List<String> nativeExtensions = [
    'mp3', 'm4a', 'aac', 'mp4', 'ogg', 'oga', 'opus', 'wav', 'wave',
    'flac', 'aif', 'aiff', 'amr', 'mid', 'midi', 'xmf', 'mxmf', 'rtttl',
    'rtx', 'ota', 'imy', '3gp', 'ts', 'mkv',
  ];

  static const List<String> extendedExtensions = [
    'ape', 'wv', 'mpc', 'tta', 'dsf', 'dff', 'dsd', 'dst', 'wma', 'aiff',
  ];

  /// Every extension the scanner will index.
  static const List<String> allExtensions = [
    ...nativeExtensions, ...extendedExtensions,
  ];

  /// Resolve an extension to a format, if Sayuri knows it.
  static AudioFormat? fromExtension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return null;
    final ext = path.substring(dot + 1).toLowerCase();
    for (final format in AudioFormat.values) {
      if (format.extensions.split('/').contains(ext)) return format;
    }
    return null;
  }

  static bool isSupported(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = path.substring(dot + 1).toLowerCase();
    return allExtensions.contains(ext);
  }
}

/// What a given engine can actually decode.
class EngineCapabilities {
  const EngineCapabilities({
    required this.name,
    required this.description,
    required this.formats,
  });

  final String name;
  final String description;
  final Set<AudioFormat> formats;

  bool supports(String path) {
    final format = AudioFormat.fromExtension(path);
    return format != null && formats.contains(format);
  }
}

/// Thrown when the active engine cannot open a file.
class UnsupportedFormatException implements Exception {
  UnsupportedFormatException(this.path, this.engine);

  final String path;
  final String engine;

  @override
  String toString() =>
      'The $engine engine cannot decode "$path". Switch to the FFmpeg engine '
      'in Settings → Playback to play this file.';
}

/// The minimal contract the player controller needs from a decoder.
abstract class AudioEngine {
  String get id;
  String get displayName;
  EngineCapabilities get capabilities;

  /// Errors from the underlying decoder, for the UI to surface.
  Stream<String> get errors;

  /// Current playback position, updated continuously.
  Duration get position;
  Duration? get duration;
  bool get isPlaying;
  bool get isBuffering;
  bool get isCompleted;
  double get volume;

  Stream<void> get stateChanges;

  Future<void> load(String path, {Duration? initialPosition});
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setSpeed(double speed);
  Future<void> setPitch(double pitch);

  /// Applies tone controls and equalizer correction live, when the engine can.
  Future<void> setEqualizer(EqualizerConfig config);

  Future<void> dispose();
}
