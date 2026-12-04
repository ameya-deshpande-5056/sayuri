import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/player/data/now_playing_widget.dart';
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
  List<Song> songs = const [_song],
  int index = 0,
  bool playing = true,
  Duration position = const Duration(seconds: 42),
}) =>
    PlayerState(
      queue: PlayQueue.start(songs, index: index),
      playing: playing,
      buffering: false,
      position: position,
      duration: songs[index].duration,
      source: PlaybackSource.library,
    );

void main() {
  group('now-playing widget snapshot', () {
    test('carries the metadata, cover and progress the widgets render', () {
      final snapshot = nowPlayingSnapshot(_state());

      expect(snapshot['version'], 1);
      expect(snapshot['title'], 'Runaway');
      expect(snapshot['artist'], 'Aurora');
      expect(snapshot['album'], 'All My Demons');
      // Both Apple extensions copy this file into the shared container; an
      // empty path makes them fall back to the placeholder artwork.
      expect(snapshot['artworkPath'], '/music/aurora/cover.jpg');
      expect(snapshot['durationMs'], 245000);
      expect(snapshot['positionMs'], 42000);
      expect(snapshot['playing'], isTrue);
    });

    test('a paused player keeps the metadata and reports the paused state', () {
      final snapshot = nowPlayingSnapshot(_state(playing: false));
      expect(snapshot['title'], 'Runaway');
      expect(snapshot['playing'], isFalse);
    });

    test('an empty player sends blanks rather than the previous track', () {
      final snapshot = nowPlayingSnapshot(PlayerState.empty);
      expect(snapshot['title'], '');
      expect(snapshot['artist'], '');
      expect(snapshot['album'], '');
      expect(snapshot['artworkPath'], '');
      expect(snapshot['durationMs'], 0);
      expect(snapshot['playing'], isFalse);
      expect(snapshot['canSkipNext'], isFalse);
      expect(snapshot['canSkipPrevious'], isFalse);
    });

    test('transport flags follow the queue, not the album', () {
      final songs = [
        _song,
        const Song(
          id: 8,
          path: '/music/aurora/second.flac',
          title: 'Second',
          duration: Duration(minutes: 3),
        ),
      ];
      final first = nowPlayingSnapshot(_state(songs: songs));
      expect(first['canSkipNext'], isTrue);
      expect(first['canSkipPrevious'], isFalse);

      final second = nowPlayingSnapshot(_state(songs: songs, index: 1));
      expect(second['canSkipNext'], isFalse);
      expect(second['canSkipPrevious'], isTrue);
    });
  });
}
