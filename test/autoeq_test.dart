import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/equalizer/data/autoeq.dart';
import 'package:sayuri/features/equalizer/data/equalizer.dart';

void main() {
  group('ParametricFilter response', () {
    test('a peaking filter reaches its gain at the centre frequency', () {
      const filter = ParametricFilter(
        type: FilterType.peaking,
        frequency: 1000,
        gainDb: 6,
        q: 1.0,
      );
      expect(filter.responseDb(1000), closeTo(6, 0.05));
      expect(filter.responseDb(20), closeTo(0, 0.2));
      expect(filter.responseDb(19000), closeTo(0, 0.2));
    });

    test('a negative peaking filter cuts at the centre', () {
      const filter = ParametricFilter(
        type: FilterType.peaking,
        frequency: 3000,
        gainDb: -5,
        q: 2.0,
      );
      expect(filter.responseDb(3000), closeTo(-5, 0.05));
    });

    test('a low shelf boosts the bass and not the treble', () {
      const filter = ParametricFilter(
        type: FilterType.lowShelf,
        frequency: 120,
        gainDb: 6,
      );
      final bass = filter.responseDb(25);
      final treble = filter.responseDb(12000);
      expect(bass, greaterThan(4));
      expect(treble, closeTo(0, 0.3));
      expect(bass, greaterThan(treble));
    });

    test('a high shelf boosts the treble and not the bass', () {
      const filter = ParametricFilter(
        type: FilterType.highShelf,
        frequency: 8000,
        gainDb: 6,
      );
      expect(filter.responseDb(15000), greaterThan(3));
      expect(filter.responseDb(40), closeTo(0, 0.3));
    });

    test('a disabled band contributes nothing', () {
      const filter = ParametricFilter(
        type: FilterType.peaking,
        frequency: 1000,
        gainDb: 12,
        enabled: false,
      );
      expect(filter.responseDb(1000), 0);
    });
  });

  group('AutoEqProfile', () {
    test('preamp is the negative of the largest boost', () {
      const profile = AutoEqProfile(
        id: 'test',
        name: 'Test',
        filters: [
          ParametricFilter(type: FilterType.peaking, frequency: 100, gainDb: 4),
          ParametricFilter(type: FilterType.peaking, frequency: 200, gainDb: -6),
        ],
      );
      expect(profile.preampDb, -4);
    });

    test('preamp is capped at -12 dB', () {
      const profile = AutoEqProfile(
        id: 'test',
        name: 'Test',
        filters: [
          ParametricFilter(type: FilterType.peaking, frequency: 100, gainDb: 30),
        ],
      );
      expect(profile.preampDb, -12);
    });

    test('sums every band response', () {
      const profile = AutoEqProfile(
        id: 'test',
        name: 'Test',
        filters: [
          ParametricFilter(type: FilterType.peaking, frequency: 1000, gainDb: 3),
          ParametricFilter(type: FilterType.peaking, frequency: 1000, gainDb: 2),
        ],
      );
      expect(profile.responseDb(1000), closeTo(5, 0.1));
      expect(profile.graphicGains([1000]).single, closeTo(5, 0.1));
    });

    test('built-in profiles render finite gains at every band', () {
      for (final profile in builtInAutoEqProfiles) {
        final gains = profile.graphicGains(EqBands.forCount(EqBandCount.thirtyTwo));
        expect(gains, hasLength(32));
        for (final gain in gains) {
          expect(gain.isFinite, isTrue);
          expect(gain.abs(), lessThan(40));
        }
      }
    });

    test('round-trips through JSON', () {
      final profile = builtInAutoEqProfiles.first;
      final restored = AutoEqProfile.fromJson(profile.toJson());
      expect(restored.id, profile.id);
      expect(restored.filters.length, profile.filters.length);
      expect(restored.filters.first.gainDb, profile.filters.first.gainDb);
    });
  });

  group('AutoEqParser', () {
    test('parses an EQ APO parametric profile', () {
      final parsed = AutoEqParser.parse('''
Preamp: -6.2 dB
Filter 1: ON PK Fc 105 Hz Gain 5.5 dB Q 0.70
Filter 2: ON LS Fc 120 Hz Gain 3.0 dB Q 0.70
Filter 3: OFF PK Fc 3000 Hz Gain -4.0 dB Q 1.41
''');
      expect(parsed.preamp, -6.2);
      expect(parsed.profile, isNotNull);
      expect(parsed.profile!.filters, hasLength(3));
      expect(parsed.profile!.filters[0].type, FilterType.peaking);
      expect(parsed.profile!.filters[1].type, FilterType.lowShelf);
      expect(parsed.profile!.filters[2].enabled, isFalse);
      expect(parsed.profile!.filters[0].frequency, 105);
    });

    test('returns null when no filters are present', () {
      final parsed = AutoEqParser.parse('just some notes\nno filters here');
      expect(parsed.profile, isNull);
    });

    test('ignores malformed filter lines with a warning', () {
      final parsed = AutoEqParser.parse('Filter 1: ON PK Fc abc Hz');
      expect(parsed.profile, isNotNull);
      expect(parsed.profile!.filters.single.frequency, 1000);
    });
  });

  group('Equalizer bands', () {
    test('exposes 10, 16 and 32 bands', () {
      expect(EqBands.forCount(EqBandCount.ten), hasLength(10));
      expect(EqBands.forCount(EqBandCount.sixteen), hasLength(16));
      expect(EqBands.forCount(EqBandCount.thirtyTwo), hasLength(32));
    });

    test('frequencies are ascending', () {
      for (final count in EqBandCount.values) {
        final frequencies = EqBands.forCount(count);
        for (var i = 1; i < frequencies.length; i++) {
          expect(frequencies[i], greaterThan(frequencies[i - 1]));
        }
      }
    });

    test('labels render kilohertz', () {
      expect(EqBands.formatHz(31), '31');
      expect(EqBands.formatHz(1000), '1k');
      expect(EqBands.formatHz(16000), '16k');
    });

    test('presets interpolate to every band count', () {
      for (final preset in eqPresets) {
        for (final count in EqBandCount.values) {
          final gains = preset.gainsFor(count);
          expect(gains, hasLength(count.bands));
          for (final gain in gains) {
            expect(gain.isFinite, isTrue);
            expect(gain.abs(), lessThanOrEqualTo(8));
          }
        }
      }
    });

    test('a flat preset is silent at every band', () {
      final gains = presetById('flat').gainsFor(EqBandCount.thirtyTwo);
      for (final gain in gains) {
        expect(gain, 0);
      }
    });

    test('bass boost is capped at +12 dB', () {
      const boost = BoostSettings(bassBoost: 5000);
      expect(boost.bassShelfDb, 12);
      expect(const BoostSettings(bassBoost: 500).bassShelfDb, closeTo(6, 0.01));
    });

    test('the logarithmic band spacing covers 20 Hz to 20 kHz', () {
      final bands = EqBands.thirtyTwo;
      expect(bands.first, closeTo(20, 0.001));
      expect(bands.last, closeTo(20000, 0.5));
      expect(math.log(bands[1] / bands[0]), closeTo(math.log(bands[2] / bands[1]), 0.01));
    });
  });
}
