import 'dart:math' as math;

import '../../../core/settings/app_settings.dart';

/// A live description of the tone controls the player should apply.
///
/// Bands are normalised so the engine layer does not need to know about the
/// equalizer UI: [frequencies] and [gains] share the same length.
class EqualizerConfig {
  const EqualizerConfig({
    this.enabled = false,
    this.frequencies = const [],
    this.gains = const [],
    this.bassBoostDb = 0,
    this.virtualizerStrength = 0,
    this.preampDb = 0,
    this.volumeBoostDb = 0,
    this.reverb = ReverbPreset.off,
  });

  static const none = EqualizerConfig();

  final bool enabled;
  final List<double> frequencies;
  final List<double> gains;

  /// Low-shelf gain around 120 Hz, already converted from the 0–1000 slider.
  final double bassBoostDb;

  /// 0–1 strength for the stereo widener.
  final double virtualizerStrength;

  /// Headroom in dB so boosted bands cannot clip; applied as a linear gain.
  final double preampDb;

  /// Output gain applied before the safety limiter, in dB (G47).
  final double volumeBoostDb;

  /// Echo/reverb character applied after the widener (G47).
  final ReverbPreset reverb;

  bool get isActive =>
      (enabled && gains.any((gain) => gain.abs() >= 0.05)) ||
      bassBoostDb.abs() >= 0.05 ||
      virtualizerStrength >= 0.01 ||
      preampDb.abs() >= 0.05 ||
      volumeBoostDb >= 0.05 ||
      reverb != ReverbPreset.off;

  /// The mpv/FFmpeg filter graph for the tone controls, or null when flat.
  ///
  /// Uses libavfilter's `equalizer`, `lowshelf`, `stereowiden` and `volume`
  /// filters, all of which libmpv can run inside `af`.
  String? get filterGraph {
    final filters = <String>[];
    if (preampDb.abs() >= 0.05) {
      final linear = math.pow(10, preampDb / 20).toDouble();
      filters.add('volume=volume=${linear.toStringAsFixed(4)}');
    }
    if (enabled && gains.isNotEmpty) {
      // One band per octave at 10 bands, 2/3 octave at 16, 1/3 at 32.
      final width = switch (frequencies.length) {
        <= 10 => 1.0,
        <= 16 => 0.67,
        _ => 0.33,
      };
      final count = math.min(frequencies.length, gains.length);
      for (var i = 0; i < count; i++) {
        final gain = gains[i].clamp(-12.0, 12.0);
        if (gain.abs() < 0.05) continue;
        filters.add(
          'equalizer=f=${frequencies[i].toStringAsFixed(1)}'
          ':width_type=o:width=${width.toStringAsFixed(2)}'
          ':g=${gain.toStringAsFixed(2)}',
        );
      }
    }
    if (bassBoostDb.abs() >= 0.05) {
      filters.add(
        'lowshelf=f=120:width_type=o:width=2'
        ':g=${bassBoostDb.clamp(0.0, 12.0).toStringAsFixed(2)}',
      );
    }
    if (virtualizerStrength >= 0.01) {
      final strength = virtualizerStrength.clamp(0.0, 1.0);
      filters.add(
        'stereowiden=delay=20'
        ':feedback=${(0.25 + strength * 0.3).toStringAsFixed(2)}'
        ':crossfeed=${(0.1 + strength * 0.3).toStringAsFixed(2)}'
        ':drymix=0.85',
      );
    }
    final reverbChain = _reverbChain(reverb);
    if (reverbChain != null) filters.add(reverbChain);
    if (volumeBoostDb >= 0.05) {
      final linear = math.pow(10, volumeBoostDb.clamp(0.0, 24.0) / 20).toDouble();
      filters.add('volume=volume=${linear.toStringAsFixed(4)}');
      // Look-ahead limiter after the boost: the gain can exceed 0 dBFS, so the
      // chain must not clip. The limiter is always last in the graph.
      filters.add('alimiter=limit=0.95:attack=5:release=60');
    }
    if (filters.isEmpty) return null;
    return 'lavfi=[${filters.join(',')}]';
  }

  static String? _reverbChain(ReverbPreset preset) => switch (preset) {
        ReverbPreset.off => null,
        ReverbPreset.room =>
          'aecho=in_gain=0.75:out_gain=0.85:delays=40|80:decays=0.35|0.22',
        ReverbPreset.hall =>
          'aecho=in_gain=0.70:out_gain=0.90:delays=90|180:decays=0.42|0.28',
        ReverbPreset.plate =>
          'aecho=in_gain=0.80:out_gain=0.88:delays=25|55:decays=0.30|0.18',
      };

  /// The complete `af` chain, adding a `scaletempo` stage when pitch shifting.
  ///
  /// Mirrors media_kit's own rate/pitch handling so the equalizer chain and the
  /// tempo stage can coexist. At [pitch] == 1 the chain is just the tone graph.
  String? audioFilterChain({double rate = 1.0, double pitch = 1.0}) {
    final parts = <String>[];
    final graph = filterGraph;
    if (graph != null) parts.add(graph);
    if ((pitch - 1.0).abs() > 0.001) {
      final scale = (rate / pitch).clamp(0.25, 4.0);
      parts.add('scaletempo:scale=${scale.toStringAsFixed(8)}');
    }
    return parts.isEmpty ? null : parts.join(',');
  }
}
