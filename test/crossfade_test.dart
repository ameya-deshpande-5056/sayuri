import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/crossfade.dart';

void main() {
  const fade = Duration(milliseconds: 2000);

  test('the outgoing deck starts at full volume and ends silent', () {
    expect(Crossfade.fadeOut(Duration.zero, fade), 1);
    expect(Crossfade.fadeOut(fade, fade), closeTo(0, 1e-9));
    expect(Crossfade.fadeOut(const Duration(seconds: 5), fade), closeTo(0, 1e-9));
  });

  test('the incoming deck starts silent and ends at full volume', () {
    expect(Crossfade.fadeIn(Duration.zero, fade), 0);
    expect(Crossfade.fadeIn(fade, fade), closeTo(1, 0.0001));
    expect(Crossfade.fadeIn(const Duration(seconds: 5), fade), 1);
  });

  test('the two decks use an equal-power curve', () {
    for (var ms = 0; ms <= 2000; ms += 100) {
      final elapsed = Duration(milliseconds: ms);
      final out = Crossfade.fadeOut(elapsed, fade);
      final into = Crossfade.fadeIn(elapsed, fade);
      expect(out * out + into * into, closeTo(1, 0.0001),
          reason: 'equal power at ${ms}ms');
    }
  });

  test('the fade window prepares the next track ahead of the boundary', () {
    expect(
      Crossfade.shouldPrepareNext(
        position: const Duration(seconds: 28),
        duration: const Duration(seconds: 30),
        fadeDuration: fade,
        gapless: true,
      ),
      isTrue,
    );
    expect(
      Crossfade.shouldPrepareNext(
        position: const Duration(seconds: 10),
        duration: const Duration(seconds: 30),
        fadeDuration: fade,
        gapless: true,
      ),
      isFalse,
    );
  });

  test('a zero-length fade never mutes either deck', () {
    expect(Crossfade.fadeOut(Duration.zero, Duration.zero), 1);
    expect(Crossfade.fadeIn(Duration.zero, Duration.zero), 1);
  });
}
