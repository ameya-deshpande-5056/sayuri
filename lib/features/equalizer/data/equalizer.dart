import 'dart:math' as math;

/// The four selectable graphic equalizer resolutions.
enum EqBandCount {
  five(5, '5 band'),
  ten(10, '10 band'),
  sixteen(16, '16 band'),
  thirtyTwo(32, '32 band');

  const EqBandCount(this.bands, this.label);
  final int bands;
  final String label;

  static EqBandCount fromBands(int bands) => switch (bands) {
        5 => EqBandCount.five,
        16 => EqBandCount.sixteen,
        32 => EqBandCount.thirtyTwo,
        _ => EqBandCount.ten,
      };
}

/// Band frequencies for each resolution.
class EqBands {
  const EqBands._();

  static const List<double> five = [60, 230, 910, 3600, 14000];

  static const List<double> ten = [
    31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000,
  ];

  static const List<double> sixteen = [
    25, 40, 63, 100, 160, 250, 400, 630, 1000, 1600, 2500, 4000, 6300,
    10000, 16000, 20000,
  ];

  /// The 32-band layout is evenly spaced on a log scale from 20 Hz to 20 kHz.
  static final List<double> thirtyTwo = List<double>.generate(
    32,
    (i) => 20 * math.pow(1000, i / 31).toDouble(),
  );

  static List<double> forCount(EqBandCount count) => switch (count) {
        EqBandCount.five => five,
        EqBandCount.ten => ten,
        EqBandCount.sixteen => sixteen,
        EqBandCount.thirtyTwo => thirtyTwo,
      };

  static List<String> labels(EqBandCount count) =>
      forCount(count).map(formatHz).toList();

  /// `31`, `1k`, `16k` style labels.
  static String formatHz(double hz) {
    if (hz >= 1000) {
      final khz = hz / 1000;
      final text = khz >= 10 ? khz.toStringAsFixed(0) : khz.toStringAsFixed(1);
      return '${text.endsWith('.0') ? text.substring(0, text.length - 2) : text}k';
    }
    return hz.toStringAsFixed(0);
  }
}

/// A named graphic-EQ preset.
///
/// Presets are described by control points in log-frequency space so the same
/// curve can be rendered at 10, 16 or 32 bands.
class EqPreset {
  const EqPreset(this.id, this.name, this.points);

  final String id;
  final String name;

  /// (frequency in Hz, gain in dB) control points.
  final List<(double, double)> points;

  /// Interpolate the curve for an arbitrary band layout.
  List<double> gainsFor(EqBandCount count) {
    final frequencies = EqBands.forCount(count);
    return frequencies.map((hz) => _gainAt(hz)).toList();
  }

  double _gainAt(double hz) {
    if (points.isEmpty) return 0;
    final logHz = math.log(hz) / math.ln10;
    final sorted = [...points]..sort((a, b) => a.$1.compareTo(b.$1));
    if (hz <= sorted.first.$1) return sorted.first.$2;
    if (hz >= sorted.last.$1) return sorted.last.$2;
    for (var i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (hz >= a.$1 && hz <= b.$1) {
        final logA = math.log(a.$1) / math.ln10;
        final logB = math.log(b.$1) / math.ln10;
        final t = logB == logA ? 0.0 : (logHz - logA) / (logB - logA);
        return a.$2 + (b.$2 - a.$2) * t;
      }
    }
    return sorted.last.$2;
  }
}

/// The preset library, all drawn from scratch.
const List<EqPreset> eqPresets = [
  EqPreset('flat', 'Flat', [(20, 0), (20000, 0)]),
  EqPreset('warm', 'Warm', [(20, 4.5), (120, 2.5), (800, 0), (6000, -1.5), (20000, -1)]),
  EqPreset('bright', 'Bright', [(20, -1), (250, 0), (3000, 2), (10000, 4), (20000, 2)]),
  EqPreset('vocal', 'Vocal', [(20, -4), (150, -2), (1200, 2.5), (3000, 3), (8000, 0), (20000, -2)]),
  EqPreset('bass', 'Bass boost', [(20, 6), (60, 5), (180, 2), (800, 0), (20000, 0)]),
  EqPreset('treble', 'Treble boost', [(20, 0), (2000, 0), (6000, 3), (12000, 5), (20000, 3)]),
  EqPreset('rock', 'Rock', [(20, 4), (80, 2), (500, -1.5), (2000, 0.5), (6000, 2.5), (20000, 3)]),
  EqPreset('pop', 'Pop', [(20, -1.5), (100, 1.5), (800, 2.5), (3000, 1.5), (10000, -1), (20000, -1.5)]),
  EqPreset('jazz', 'Jazz', [(20, 3), (150, 1.5), (700, -1), (2500, 1), (8000, 2), (20000, 1.5)]),
  EqPreset('classical', 'Classical', [(20, 2.5), (300, 0), (1500, 0.5), (5000, 1.5), (12000, 2), (20000, 1)]),
  EqPreset('electronic', 'Electronic', [(20, 5), (90, 3), (600, -2), (3000, 1), (9000, 3.5), (20000, 2)]),
  EqPreset('acoustic', 'Acoustic', [(20, 2), (200, 0.5), (1000, 1), (4000, 1.5), (20000, 0)]),
];

EqPreset presetById(String id) =>
    eqPresets.firstWhere((p) => p.id == id, orElse: () => eqPresets.first);

/// Bass boost and virtualizer ranges match a hardware-style boost control.
class BoostSettings {
  const BoostSettings({this.bassBoost = 0, this.virtualizer = 0});

  final double bassBoost;
  final double virtualizer;

  static const double maxBassBoost = 1000;
  static const double maxVirtualizer = 1000;

  /// Normalised strength (0–1) of the bass shelf.
  double get bassStrength => (bassBoost / maxBassBoost).clamp(0.0, 1.0);

  /// Normalised strength (0–1) of the virtualizer.
  double get virtualizerStrength =>
      (virtualizer / maxVirtualizer).clamp(0.0, 1.0);

  /// Low-shelf gain in dB applied by the bass boost slider, capped at +12 dB
  /// so the boost cannot clip a full-scale mix.
  double get bassShelfDb => (bassStrength * 12).clamp(0.0, 12.0);
}
