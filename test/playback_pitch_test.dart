import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/player_controller.dart';

/// Oto's `pref_lock_pitch_to_speed` (default false): when on, the pitch follows
/// the speed slider; when off the two controls are independent (G41).
void main() {
  group('lock pitch to speed (G41)', () {
    test('independent when off', () {
      expect(
        effectivePitch(lockPitchToSpeed: false, speed: 1.25, pitch: 0.9),
        0.9,
      );
    });

    test('follows speed when on', () {
      expect(
        effectivePitch(lockPitchToSpeed: true, speed: 1.25, pitch: 0.9),
        1.25,
      );
    });
  });
}
