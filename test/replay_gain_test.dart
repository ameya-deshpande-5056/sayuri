import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/features/player/data/crossfade.dart';
import 'package:sayuri/features/player/data/replay_gain.dart';

Song withGain({double? track, double? album}) => Song(
      id: 1,
      path: '/music/a.flac',
      title: 'Track',
      duration: const Duration(minutes: 4),
      replayGainTrack: track,
      replayGainAlbum: album,
    );

void main() {
  group('ReplayGain', () {
    test('returns null when disabled', () {
      expect(
        ReplayGain.gainDb(
          withGain(track: -6),
          mode: ReplayGainMode.off,
          preampDb: 0,
        ),
        isNull,
      );
    });

    test('adds the preamp to the track tag', () {
      expect(
        ReplayGain.gainDb(
          withGain(track: -6),
          mode: ReplayGainMode.track,
          preampDb: 2,
        ),
        -4,
      );
    });

    test('prefers the album tag in album mode', () {
      expect(
        ReplayGain.gainDb(
          withGain(track: -6, album: -3),
          mode: ReplayGainMode.album,
          preampDb: 0,
        ),
        -3,
      );
    });

    test('falls back to the track tag when the album tag is missing', () {
      expect(
        ReplayGain.gainDb(
          withGain(track: -6),
          mode: ReplayGainMode.album,
          preampDb: 0,
        ),
        -6,
      );
    });

    test('returns null without a tag', () {
      expect(
        ReplayGain.gainDb(
          withGain(),
          mode: ReplayGainMode.track,
          preampDb: 0,
        ),
        isNull,
      );
    });

    test('converts decibels to a linear multiplier', () {
      expect(ReplayGain.dbToLinear(0), closeTo(1, 1e-9));
      expect(ReplayGain.dbToLinear(-6), closeTo(0.501, 0.001));
      expect(ReplayGain.dbToLinear(6), closeTo(1.995, 0.001));
    });

    test('clamps the resulting volume', () {
      final louder = ReplayGain.volumeFor(
        withGain(track: 12),
        mode: ReplayGainMode.track,
        preampDb: 12,
        volume: 1,
      );
      expect(louder, 1);
      final quiet = ReplayGain.volumeFor(
        withGain(track: -30),
        mode: ReplayGainMode.track,
        preampDb: 0,
        volume: 1,
      );
      expect(quiet, lessThan(1));
      expect(quiet, greaterThanOrEqualTo(0));
    });

    test('knows when a tag would clip', () {
      expect(
        ReplayGain.wouldClip(
          withGain(track: 3),
          mode: ReplayGainMode.track,
          preampDb: 0,
        ),
        isTrue,
      );
      expect(
        ReplayGain.wouldClip(
          withGain(track: -3),
          mode: ReplayGainMode.track,
          preampDb: 0,
        ),
        isFalse,
      );
    });
  });

  group('Crossfade', () {
    const fade = Duration(seconds: 4);

    test('starts at full volume and ends silent', () {
      expect(Crossfade.fadeOut(Duration.zero, fade), closeTo(1, 1e-9));
      expect(Crossfade.fadeOut(fade, fade), closeTo(0, 1e-9));
      expect(Crossfade.fadeIn(Duration.zero, fade), closeTo(0, 1e-9));
      expect(Crossfade.fadeIn(fade, fade), closeTo(1, 1e-9));
    });

    test('is monotonic and equal-power at the midpoint', () {
      expect(
        Crossfade.fadeOut(const Duration(seconds: 1), fade),
        greaterThan(Crossfade.fadeOut(const Duration(seconds: 2), fade)),
      );
      final out = Crossfade.fadeOut(const Duration(seconds: 2), fade);
      final inside = Crossfade.fadeIn(const Duration(seconds: 2), fade);
      // Equal power in amplitude: the squared gains sum to one.
      expect(out * out + inside * inside, closeTo(1, 1e-6));
    });

    test('handles a zero-length fade safely', () {
      expect(Crossfade.fadeOut(Duration.zero, Duration.zero), 1);
      expect(Crossfade.fadeIn(Duration.zero, Duration.zero), 1);
    });

    test('prepares the next track near the end', () {
      expect(
        Crossfade.shouldPrepareNext(
          position: const Duration(seconds: 57),
          duration: const Duration(seconds: 60),
          fadeDuration: const Duration(seconds: 5),
          gapless: false,
        ),
        isTrue,
      );
      expect(
        Crossfade.shouldPrepareNext(
          position: const Duration(seconds: 10),
          duration: const Duration(seconds: 60),
          fadeDuration: const Duration(seconds: 5),
          gapless: false,
        ),
        isFalse,
      );
    });
  });
}
