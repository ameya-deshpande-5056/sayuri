import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/player_controller.dart';

void main() {
  group('pause/resume fade ramp (G9)', () {
    test('starts at from and ends at to', () {
      expect(
        fadeVolumeAt(elapsedMs: 0, durationMs: 100, from: 0.8, to: 0.0),
        closeTo(0.8, 1e-9),
      );
      expect(
        fadeVolumeAt(elapsedMs: 100, durationMs: 100, from: 0.8, to: 0.0),
        0.0,
      );
    });

    test('is monotonic across the ramp', () {
      final values = [
        for (var ms = 0; ms <= 100; ms += 10)
          fadeVolumeAt(elapsedMs: ms, durationMs: 100, from: 0.0, to: 1.0),
      ];
      for (var i = 1; i < values.length; i++) {
        expect(values[i], greaterThanOrEqualTo(values[i - 1]));
      }
    });

    test('midpoint is close to 0.5', () {
      expect(
        fadeVolumeAt(elapsedMs: 50, durationMs: 100, from: 0.0, to: 1.0),
        closeTo(0.5, 1e-9),
      );
    });

    test('clamps elapsed beyond the duration', () {
      expect(
        fadeVolumeAt(elapsedMs: 250, durationMs: 100, from: 0.0, to: 1.0),
        1.0,
      );
    });

    test('a zero duration returns the target immediately', () {
      expect(
        fadeVolumeAt(elapsedMs: 0, durationMs: 0, from: 0.8, to: 0.0),
        0.0,
      );
    });

    test('a downward ramp begins at the current volume', () {
      expect(
        fadeVolumeAt(elapsedMs: 0, durationMs: 100, from: 0.6, to: 0.0),
        closeTo(0.6, 1e-9),
      );
    });
  });
}
