import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../tags/data/tag_io.dart';

/// Lazily reads embedded audio tags/specs from [path] when the library row
/// is missing bitrate, sample rate, or channel count (e.g. MediaStore scans).
final songAudioSpecsProvider =
    FutureProvider.family<AudioTags?, String>((ref, path) async {
  if (path.isEmpty) return null;
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    return TagIO.read(file);
  } catch (_) {
    return null;
  }
});

/// Returns a clean uppercase audio codec/format label for [song], ignoring
/// tag-container names such as `ID3v2.3` or `APEv2`.
String normalizeAudioCodec(Song song, [AudioTags? probed]) {
  final ext = song.path.contains('.')
      ? song.path.split('.').last.trim().toUpperCase()
      : '';

  for (final candidate in [probed?.container, song.format]) {
    final raw = (candidate ?? '').trim();
    if (raw.isEmpty) continue;
    final upper = raw.toUpperCase();
    if (upper == 'UNKNOWN' ||
        upper.startsWith('ID3') ||
        upper.startsWith('APE')) {
      continue;
    }
    if (upper == 'OGG OPUS') return 'OPUS';
    if (upper == 'OGG VORBIS') return 'OGG';
    return upper;
  }
  return ext.length <= 6 ? ext : '';
}

/// Resolves the effective bitrate in kbps, avoiding double-scaling values that
/// are already stored in kbps (including >1000 kbps lossless tracks).
int? effectiveBitrateKbps(Song song, [AudioTags? probed]) {
  final raw = (song.bitrate != null && song.bitrate! > 0)
      ? song.bitrate
      : probed?.bitrate;
  if (raw != null && raw > 0) {
    // Only values >= 100000 are bps from raw MediaStore/FFmpeg metadata.
    return raw >= 100000 ? raw ~/ 1000 : raw;
  }
  if (song.duration.inMilliseconds > 0 &&
      song.sizeBytes != null &&
      song.sizeBytes! > 0) {
    return ((song.sizeBytes! * 8) / song.duration.inMilliseconds).round();
  }
  return null;
}

/// Resolves the effective sample rate in Hz.
int? effectiveSampleRateHz(Song song, [AudioTags? probed]) {
  if (song.sampleRate != null && song.sampleRate! > 0) return song.sampleRate;
  if (probed?.sampleRate != null && probed!.sampleRate! > 0) {
    return probed.sampleRate;
  }
  return null;
}

/// Formats `CODEC • XXX kbps • YY.Y kHz` for the Now Playing telemetry line.
String formatAudioTelemetry(Song song, [AudioTags? probed]) {
  final parts = <String>[];
  final codec = normalizeAudioCodec(song, probed);
  if (codec.isNotEmpty) parts.add(codec);

  final kbps = effectiveBitrateKbps(song, probed);
  if (kbps != null && kbps > 0) parts.add('$kbps kbps');

  final hz = effectiveSampleRateHz(song, probed);
  if (hz != null && hz > 0) {
    final khz = hz / 1000.0;
    final label =
        khz % 1.0 == 0.0 ? khz.toInt().toString() : khz.toStringAsFixed(1);
    parts.add('$label kHz');
  }
  return parts.join(' • ');
}
