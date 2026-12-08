import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/cast/data/cast_controller.dart';

/// Oto lets Cast's `ReconnectionService` rejoin a dropped receiver; Sayuri's
/// equivalent policy is asserted here without a receiver (G28).
void main() {
  group('cast reconnection policy (G28)', () {
    test('tries three times, then hands playback back to the phone', () {
      expect(shouldReconnectCast(0), isTrue);
      expect(shouldReconnectCast(1), isTrue);
      expect(shouldReconnectCast(2), isTrue);
      expect(shouldReconnectCast(castReconnectAttempts), isFalse);
    });

    test('backs off 2 s per attempt', () {
      expect(castReconnectDelay(1), const Duration(seconds: 2));
      expect(castReconnectDelay(2), const Duration(seconds: 4));
      expect(castReconnectDelay(3), const Duration(seconds: 6));
    });
  });
}
