import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/player/data/native_media_session.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/player/data/queue.dart';

const _song = Song(
  id: 7,
  path: '/music/aurora/runaway.flac',
  title: 'Runaway',
  artist: 'Aurora',
  album: 'All My Demons',
  artworkPath: '/music/aurora/cover.jpg',
  duration: Duration(seconds: 245),
);

PlayerState _state({
  Song? song = _song,
  bool playing = true,
  Duration position = const Duration(seconds: 42),
}) =>
    PlayerState(
      queue: PlayQueue(songs: [if (song != null) song]),
      playing: playing,
      buffering: false,
      position: position,
      duration: song?.duration ?? Duration.zero,
      source: PlaybackSource.library,
    );

void main() {
  group('media state payload', () {
    test('carries the track, progress and cover for the widgets', () {
      final payload = mediaStatePayload(_state());

      expect(payload['title'], 'Runaway');
      expect(payload['artist'], 'Aurora');
      expect(payload['album'], 'All My Demons');
      // The Android widget draws this file; without it the widget falls back
      // to the launcher icon.
      expect(payload['artworkPath'], '/music/aurora/cover.jpg');
      expect(payload['durationMs'], 245000);
      expect(payload['positionMs'], 42000);
      expect(payload['playing'], isTrue);
    });

    test('pauses keep the same metadata', () {
      final payload = mediaStatePayload(_state(playing: false));
      expect(payload['title'], 'Runaway');
      expect(payload['playing'], isFalse);
    });

    test('an empty player sends blanks, not stale values', () {
      final payload = mediaStatePayload(_state(song: null, playing: false));
      expect(payload['title'], '');
      expect(payload['artist'], '');
      expect(payload['album'], '');
      expect(payload['artworkPath'], '');
      expect(payload['durationMs'], 0);
      expect(payload['playing'], isFalse);
    });
  });
}
