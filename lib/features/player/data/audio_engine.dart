/// The playback engine contract shared by the system and universal pipelines.
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
    'mp3', 'm4a', 'aac', 'ogg', 'oga', 'opus', 'wav', 'wave',
    'flac', 'aif', 'aiff', 'amr', 'mid', 'midi', 'xmf', 'mxmf', 'rtttl',
    'rtx', 'ota', 'imy',
  ];

  static const List<String> extendedExtensions = [
    'ape', 'wv', 'mpc', 'tta', 'dsf', 'dff', 'dsd', 'dst', 'wma', 'aiff',
  ];

  static const Set<String> videoExtensions = {
    'mp4', 'mkv', 'avi', 'webm', 'mov', 'wmv', 'flv', 'm4v', '3gp', '3g2',
    'ts', 'mts', 'm2ts', 'vob', 'ogv', 'mpg', 'mpeg', 'rm', 'rmvb',
  };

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

  static bool isVideoExtension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = path.substring(dot + 1).toLowerCase();
    return videoExtensions.contains(ext);
  }

  static bool isSupported(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0) return false;
    final ext = path.substring(dot + 1).toLowerCase();
    return allExtensions.contains(ext);
  }

  /// Inspects both extension and container magic bytes so video files disguised
  /// with audio extensions are rejected and extensionless audio files can
  /// still be identified.
  static bool isSupportedAudioFile(File file) {
    final path = file.path;
    if (isVideoExtension(path)) return false;

    final hasSupportedExt = isSupported(path);
    Uint8List header;
    try {
      if (!file.existsSync()) return hasSupportedExt;
      final raf = file.openSync(mode: FileMode.read);
      try {
        header = raf.readSync(64);
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return hasSupportedExt;
    }

    if (header.length < 4) {
      return hasSupportedExt;
    }
    return isSupportedAudioBytes(header, path: path);
  }

  /// Pure magic-byte + extension classifier for audio vs video/non-audio.
  static bool isSupportedAudioBytes(Uint8List header, {String? path}) {
    if (path != null && isVideoExtension(path)) return false;
    final hasSupportedExt = path != null && isSupported(path);
    if (header.length < 4) return hasSupportedExt;

    // Reject known video and non-audio container signatures regardless of extension.
    // EBML (Matroska / WebM)
    if (header[0] == 0x1A &&
        header[1] == 0x45 &&
        header[2] == 0xDF &&
        header[3] == 0xA3) {
      return false;
    }
    // FLV
    if (header[0] == 0x46 &&
        header[1] == 0x4C &&
        header[2] == 0x56 &&
        header[3] == 0x01) {
      return false;
    }
    // PNG / JPEG / PDF / ZIP
    if ((header[0] == 0x89 &&
            header[1] == 0x50 &&
            header[2] == 0x4E &&
            header[3] == 0x47) ||
        (header[0] == 0xFF && header[1] == 0xD8 && header[2] == 0xFF) ||
        (header[0] == 0x25 &&
            header[1] == 0x50 &&
            header[2] == 0x44 &&
            header[3] == 0x46) ||
        (header[0] == 0x50 &&
            header[1] == 0x4B &&
            header[2] == 0x03 &&
            header[3] == 0x04)) {
      return false;
    }
    // RIFF: allow WAVE, reject AVI and other RIFF video.
    if (header.length >= 12 &&
        header[0] == 0x52 &&
        header[1] == 0x49 &&
        header[2] == 0x46 &&
        header[3] == 0x46) {
      final form = String.fromCharCodes(header.sublist(8, 12));
      if (form == 'WAVE') return true;
      return false;
    }
    // ISO BMFF (ftyp at offset 4): distinguish M4A audio from MP4/M4V/MOV/3GP video.
    if (header.length >= 12 &&
        header[4] == 0x66 &&
        header[5] == 0x74 &&
        header[6] == 0x79 &&
        header[7] == 0x70) {
      final brand = String.fromCharCodes(header.sublist(8, 12));
      const audioBrands = {'M4A ', 'M4B ', 'M4P '};
      const videoBrands = {
        'M4V ', 'qt  ', '3gp4', '3gp5', '3gp6', '3g2a', 'avc1', 'mp41', 'mp42',
      };
      if (audioBrands.contains(brand)) return true;
      if (videoBrands.contains(brand)) {
        return false;
      }
      // Generic 'isom'/'iso2' is allowed only with an explicit .m4a extension.
      final ext = path != null && path.contains('.')
          ? path.substring(path.lastIndexOf('.') + 1).toLowerCase()
          : '';
      return ext == 'm4a';
    }
    // Ogg: reject Ogg Theora video, accept Vorbis/Opus/FLAC audio.
    if (header[0] == 0x4F &&
        header[1] == 0x67 &&
        header[2] == 0x67 &&
        header[3] == 0x53) {
      final ascii = String.fromCharCodes(header);
      if (ascii.contains('theora')) return false;
      return true;
    }

    // Known audio signatures (also enables extensionless audio files).
    final tag4 = String.fromCharCodes(header.sublist(0, 4));
    if (tag4 == 'fLaC' ||
        tag4 == 'MAC ' ||
        tag4 == 'wvpk' ||
        tag4 == 'MPCK' ||
        tag4 == 'TTA1' ||
        tag4 == 'DSD ' ||
        tag4 == 'FRM8' ||
        tag4 == 'MThd') {
      return true;
    }
    if (header[0] == 0x49 && header[1] == 0x44 && header[2] == 0x33) {
      return true; // ID3v2
    }
    if (tag4.startsWith('MP+') ||
        (header.length >= 5 &&
            String.fromCharCodes(header.sublist(0, 5)) == '#!AMR')) {
      return true;
    }
    if (tag4 == 'FORM' && header.length >= 12) {
      final form = String.fromCharCodes(header.sublist(8, 12));
      if (form == 'AIFF' || form == 'AIFC') return true;
    }
    // MPEG/ADTS frame sync (0xFF 0xE0..0xFF with non-reserved layer).
    if (header[0] == 0xFF &&
        (header[1] & 0xE0) == 0xE0 &&
        (header[1] & 0x06) != 0x00) {
      return true;
    }

    return hasSupportedExt;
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
