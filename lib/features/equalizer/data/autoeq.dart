import 'dart:math' as math;

/// The parametric filter shapes used by AutoEq profiles.
enum FilterType {
  peaking,
  lowShelf,
  highShelf,
  lowPass,
  highPass,
  bandPass,
  notch;

  static FilterType? parse(String token) => switch (token.toUpperCase()) {
        'PK' || 'PEAK' || 'PEAKING' || 'PKG' => FilterType.peaking,
        'LS' || 'LOWSHELF' || 'LOW_SHELF' || 'LSC' => FilterType.lowShelf,
        'HS' || 'HIGHSHELF' || 'HIGH_SHELF' || 'HSC' => FilterType.highShelf,
        'LP' || 'LOWPASS' || 'LOW_PASS' => FilterType.lowPass,
        'HP' || 'HIGHPASS' || 'HIGH_PASS' => FilterType.highPass,
        'BP' || 'BANDPASS' || 'BAND_PASS' => FilterType.bandPass,
        'NO' || 'NOTCH' => FilterType.notch,
        _ => null,
      };
}

/// A single parametric band from an AutoEq / EQ APO style profile.
class ParametricFilter {
  const ParametricFilter({
    required this.type,
    required this.frequency,
    this.gainDb = 0,
    this.q = 0.707,
    this.slopeDbPerOct = 6,
    this.enabled = true,
  });

  final FilterType type;
  final double frequency;
  final double gainDb;
  final double q;
  final double slopeDbPerOct;
  final bool enabled;

  Map<String, Object?> toJson() => {
        'type': type.name,
        'frequency': frequency,
        'gainDb': gainDb,
        'q': q,
        'slopeDbPerOct': slopeDbPerOct,
        'enabled': enabled,
      };

  factory ParametricFilter.fromJson(Map<String, Object?> json) =>
      ParametricFilter(
        type: FilterType.values.firstWhere(
          (e) => e.name == json['type'],
          orElse: () => FilterType.peaking,
        ),
        frequency: (json['frequency'] as num?)?.toDouble() ?? 1000,
        gainDb: (json['gainDb'] as num?)?.toDouble() ?? 0,
        q: (json['q'] as num?)?.toDouble() ?? 0.707,
        slopeDbPerOct: (json['slopeDbPerOct'] as num?)?.toDouble() ?? 6,
        enabled: json['enabled'] as bool? ?? true,
      );

  /// Magnitude response of this band at [hz] for a given [sampleRate].
  ///
  /// Returns 0 dB when the band is disabled.
  double responseDb(double hz, {double sampleRate = 48000}) {
    if (!enabled) return 0;
    if (hz <= 0 || hz >= sampleRate / 2) return 0;
    final coefficients = _coefficients(sampleRate);
    if (coefficients == null) return 0;
    return _magnitudeDb(coefficients, hz, sampleRate);
  }

  List<double>? _coefficients(double fs) {
    final f = frequency.clamp(1.0, fs / 2 - 1);
    final a = math.pow(10, gainDb / 40).toDouble();
    final w0 = 2 * math.pi * f / fs;
    final cosW0 = math.cos(w0);
    final sinW0 = math.sin(w0);
    final qq = q <= 0 ? 0.707 : q;
    switch (type) {
      case FilterType.peaking:
        final alpha = sinW0 / (2 * qq);
        final b0 = 1 + alpha * a;
        final b1 = -2 * cosW0;
        final b2 = 1 - alpha * a;
        final a0 = 1 + alpha / a;
        final a1 = -2 * cosW0;
        final a2 = 1 - alpha / a;
        return [b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0];
      case FilterType.lowShelf:
      case FilterType.highShelf:
        final shelf = _shelfCoefficients(
          fs: fs, f: f, a: a, cosW0: cosW0, sinW0: sinW0,
          high: type == FilterType.highShelf,
        );
        return shelf;
      case FilterType.lowPass:
      case FilterType.highPass:
        final alpha = sinW0 / (2 * qq);
        final b0 = type == FilterType.lowPass ? (1 - cosW0) / 2 : (1 + cosW0) / 2;
        final b1 = type == FilterType.lowPass ? 1 - cosW0 : -(1 + cosW0);
        final b2 = b0;
        final a0 = 1 + alpha;
        final a1 = -2 * cosW0;
        final a2 = 1 - alpha;
        return [b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0];
      case FilterType.bandPass:
      case FilterType.notch:
        final alpha = sinW0 / (2 * qq);
        final b0 = type == FilterType.bandPass ? alpha : 1;
        final b1 = type == FilterType.bandPass ? 0 : -2 * cosW0;
        final b2 = type == FilterType.bandPass ? -alpha : 1;
        final a0 = 1 + alpha;
        final a1 = -2 * cosW0;
        final a2 = 1 - alpha;
        return [b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0];
    }
  }

  /// RBJ cookbook shelving filter with a shelf slope of 1.
  List<double> _shelfCoefficients({
    required double fs,
    required double f,
    required double a,
    required double cosW0,
    required double sinW0,
    required bool high,
  }) {
    final alpha = sinW0 / 2 * math.sqrt(2);
    final twoSqrtAalpha = 2 * math.sqrt(a) * alpha;
    final aPlus1 = a + 1;
    final aMinus1 = a - 1;
    final cosTerm = (aMinus1) * cosW0;
    final double b0;
    final double b1;
    final double b2;
    final double a0;
    final double a1;
    final double a2;
    if (high) {
      b0 = a * (aPlus1 + cosTerm + twoSqrtAalpha);
      b1 = -2 * a * (aMinus1 + aPlus1 * cosW0);
      b2 = a * (aPlus1 + cosTerm - twoSqrtAalpha);
      a0 = aPlus1 - cosTerm + twoSqrtAalpha;
      a1 = 2 * (aMinus1 - aPlus1 * cosW0);
      a2 = aPlus1 - cosTerm - twoSqrtAalpha;
    } else {
      b0 = a * (aPlus1 - cosTerm + twoSqrtAalpha);
      b1 = 2 * a * (aMinus1 - aPlus1 * cosW0);
      b2 = a * (aPlus1 - cosTerm - twoSqrtAalpha);
      a0 = aPlus1 + cosTerm + twoSqrtAalpha;
      a1 = -2 * (aMinus1 + aPlus1 * cosW0);
      a2 = aPlus1 + cosTerm - twoSqrtAalpha;
    }
    return [b0 / a0, b1 / a0, b2 / a0, 1, a1 / a0, a2 / a0];
  }

  static double _magnitudeDb(List<double> c, double hz, double fs) {
    final w = 2 * math.pi * hz / fs;
    final cosW = math.cos(w);
    final sinW = math.sin(w);
    final cos2W = math.cos(2 * w);
    final sin2W = math.sin(2 * w);
    // H(z) = (b0 + b1 z^-1 + b2 z^-2) / (a0 + a1 z^-1 + a2 z^-2)
    final numRe = c[0] + c[1] * cosW + c[2] * cos2W;
    final numIm = -(c[1] * sinW + c[2] * sin2W);
    final denRe = c[3] + c[4] * cosW + c[5] * cos2W;
    final denIm = -(c[4] * sinW + c[5] * sin2W);
    final num = math.sqrt(numRe * numRe + numIm * numIm);
    final den = math.sqrt(denRe * denRe + denIm * denIm);
    if (den == 0) return 0;
    final ratio = num / den;
    return ratio <= 0 ? -120 : 20 * (math.log(ratio) / math.ln10);
  }
}

/// A complete AutoEq-style correction profile.
class AutoEqProfile {
  const AutoEqProfile({
    required this.id,
    required this.name,
    required this.filters,
    this.brand,
    this.source = 'built-in',
  });

  final String id;
  final String name;
  final String? brand;
  final List<ParametricFilter> filters;
  final String source;

  /// The preamp needed to avoid clipping: the negative of the largest boost,
  /// capped at −12 dB.
  double get preampDb {
    var maxBoost = 0.0;
    for (final filter in filters) {
      if (filter.enabled && filter.gainDb > maxBoost) maxBoost = filter.gainDb;
    }
    if (maxBoost == 0) return 0;
    return -(maxBoost > 12 ? 12.0 : maxBoost);
  }

  /// Combined magnitude response in dB at [hz].
  double responseDb(double hz, {double sampleRate = 48000}) {
    var sum = 0.0;
    for (final filter in filters) {
      sum += filter.responseDb(hz, sampleRate: sampleRate);
    }
    return sum;
  }

  /// Render the profile as graphic-EQ gains for a band layout.
  List<double> graphicGains(List<double> bandFrequencies) =>
      bandFrequencies.map(responseDb).toList();

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'brand': brand,
        'source': source,
        'filters': filters.map((f) => f.toJson()).toList(),
      };

  factory AutoEqProfile.fromJson(Map<String, Object?> json) => AutoEqProfile(
        id: json['id'] as String? ?? 'imported',
        name: json['name'] as String? ?? 'Imported profile',
        brand: json['brand'] as String?,
        source: json['source'] as String? ?? 'imported',
        filters: [
          for (final filter in (json['filters'] as List? ?? const []))
            ParametricFilter.fromJson((filter as Map).cast<String, Object?>()),
        ],
      );
}

/// Parses EQ APO / AutoEq parametric profile text.
///
/// Accepts lines such as:
/// `Filter 1: ON PK Fc 105 Hz Gain -2.5 dB Q 0.70`
/// and `Preamp: -3.2 dB`.
class AutoEqParser {
  const AutoEqParser._();

  static final RegExp _filterLine = RegExp(
    r'^Filter\s*\d+\s*:\s*(\w+)\s+(\w+)'
    r'(?:\s+Fc\s+(-?[\d.]+)\s*Hz)?'
    r'(?:\s+Gain\s+(-?[\d.]+)\s*dB)?'
    r'(?:\s+Q\s+(-?[\d.]+))?'
    r'(?:\s+S\s+(-?[\d.]+)\s*dB)?',
    caseSensitive: false,
  );

  static final RegExp _preampLine =
      RegExp(r'^Preamp\s*:\s*(-?[\d.]+)\s*dB', caseSensitive: false);

  static ({AutoEqProfile? profile, double? preamp, List<String> warnings}) parse(
    String raw, {
    String name = 'Imported profile',
    String id = 'imported',
  }) {
    final filters = <ParametricFilter>[];
    final warnings = <String>[];
    double? preamp;
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
      final preampMatch = _preampLine.firstMatch(trimmed);
      if (preampMatch != null) {
        preamp = double.tryParse(preampMatch.group(1)!);
        continue;
      }
      final match = _filterLine.firstMatch(trimmed);
      if (match == null) {
        if (trimmed.toLowerCase().startsWith('filter')) {
          warnings.add('Could not understand "$trimmed"');
        }
        continue;
      }
      final type = FilterType.parse(match.group(2)!) ??
          FilterType.parse(match.group(1)!) ??
          FilterType.peaking;
      final enabled = match.group(1)!.toUpperCase() != 'OFF';
      final frequency = double.tryParse(match.group(3) ?? '') ?? 1000;
      if (frequency <= 0) {
        warnings.add('Ignored a filter with an invalid frequency');
        continue;
      }
      filters.add(ParametricFilter(
        type: type,
        frequency: frequency,
        gainDb: double.tryParse(match.group(4) ?? '') ?? 0,
        q: double.tryParse(match.group(5) ?? '') ?? 0.707,
        slopeDbPerOct: double.tryParse(match.group(6) ?? '') ?? 6,
        enabled: enabled,
      ));
    }
    if (filters.isEmpty) {
      return (profile: null, preamp: preamp, warnings: warnings);
    }
    return (
      profile: AutoEqProfile(id: id, name: name, filters: filters),
      preamp: preamp,
      warnings: warnings,
    );
  }
}

/// A small, original catalogue of correction curves shipped with Sayuri.
///
/// These are neutral starting points written for Sayuri, not copies of any
/// third-party measurement database. Users can import any profile they own.
const List<AutoEqProfile> builtInAutoEqProfiles = [
  AutoEqProfile(
    id: 'neutral-open',
    name: 'Neutral open-back',
    brand: 'Sayuri Studio',
    filters: [
      ParametricFilter(type: FilterType.lowShelf, frequency: 105, gainDb: 3.5, q: 0.7),
      ParametricFilter(type: FilterType.peaking, frequency: 1800, gainDb: -1.8, q: 1.4),
      ParametricFilter(type: FilterType.peaking, frequency: 4200, gainDb: 2.4, q: 2.0),
      ParametricFilter(type: FilterType.peaking, frequency: 7800, gainDb: -2.0, q: 2.5),
      ParametricFilter(type: FilterType.highShelf, frequency: 11000, gainDb: -1.0, q: 0.7),
    ],
  ),
  AutoEqProfile(
    id: 'neutral-iem',
    name: 'Neutral IEM',
    brand: 'Sayuri Studio',
    filters: [
      ParametricFilter(type: FilterType.lowShelf, frequency: 80, gainDb: -2.5, q: 0.7),
      ParametricFilter(type: FilterType.peaking, frequency: 2600, gainDb: 4.0, q: 1.2),
      ParametricFilter(type: FilterType.peaking, frequency: 5200, gainDb: -4.5, q: 3.0),
      ParametricFilter(type: FilterType.peaking, frequency: 8000, gainDb: 1.5, q: 2.0),
      ParametricFilter(type: FilterType.highShelf, frequency: 9000, gainDb: 2.0, q: 0.7),
    ],
  ),
  AutoEqProfile(
    id: 'monitor-flat',
    name: 'Monitor flat',
    brand: 'Sayuri Studio',
    filters: [
      ParametricFilter(type: FilterType.lowShelf, frequency: 120, gainDb: 1.5, q: 0.7),
      ParametricFilter(type: FilterType.peaking, frequency: 900, gainDb: -1.0, q: 1.0),
      ParametricFilter(type: FilterType.peaking, frequency: 3200, gainDb: 1.2, q: 1.4),
      ParametricFilter(type: FilterType.highShelf, frequency: 9500, gainDb: -1.5, q: 0.7),
    ],
  ),
  AutoEqProfile(
    id: 'warm-headphone',
    name: 'Warm over-ear',
    brand: 'Sayuri Studio',
    filters: [
      ParametricFilter(type: FilterType.lowShelf, frequency: 100, gainDb: 5.0, q: 0.7),
      ParametricFilter(type: FilterType.peaking, frequency: 350, gainDb: -2.0, q: 1.0),
      ParametricFilter(type: FilterType.peaking, frequency: 1500, gainDb: 1.0, q: 1.2),
      ParametricFilter(type: FilterType.peaking, frequency: 6500, gainDb: -3.0, q: 2.0),
    ],
  ),
];
