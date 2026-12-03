import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/player/data/queue.dart';

Song song(int id) => Song(
      id: id,
      path: '/music/$id.mp3',
      title: 'Song $id',
      duration: const Duration(minutes: 3),
      album: 'Album ${id % 3}',
      artist: 'Artist ${id % 2}',
    );

List<Song> songs(int count) => [for (var i = 0; i < count; i++) song(i)];

void main() {
  group('PlayQueue navigation', () {
    test('advances through the list and stops at the end', () {
      var queue = PlayQueue.start(songs(3));
      expect(queue.current?.id, 0);

      queue = queue.advance()!;
      expect(queue.current?.id, 1);
      queue = queue.advance()!;
      expect(queue.current?.id, 2);

      expect(queue.advance(), isNull);
      expect(queue.hasNext, isFalse);
    });

    test('repeat all wraps back to the first track', () {
      final queue = PlayQueue.start(songs(3), index: 2)
          .setRepeat(RepeatMode.all);

      final next = queue.advance()!;
      expect(next.current?.id, 0);
      expect(next.repeat, RepeatMode.all);
    });

    test('repeat one replays only on automatic advances', () {
      final queue = PlayQueue.start(songs(3), index: 1)
          .setRepeat(RepeatMode.one);

      expect(queue.advance(automatic: true)?.current?.id, 1);
      expect(queue.advance()?.current?.id, 2);
    });

    test('rewind wraps to the last track when repeating all', () {
      final queue = PlayQueue.start(songs(3)).setRepeat(RepeatMode.all);
      expect(queue.rewind()?.current?.id, 2);
      expect(PlayQueue.start(songs(3)).rewind(), isNull);
    });

    test('an empty queue has no current track', () {
      final queue = PlayQueue.empty();
      expect(queue.hasCurrent, isFalse);
      expect(queue.advance(), isNull);
      expect(queue.rewind(), isNull);
    });
  });

  group('PlayQueue editing', () {
    test('removing the current track keeps the cursor in range', () {
      final queue = PlayQueue.start(songs(3), index: 1);
      final next = queue.removeAt(1);
      expect(next.length, 2);
      expect(next.index, 1);
      expect(next.current?.id, 2);
    });

    test('removing before the cursor shifts the cursor back', () {
      final queue = PlayQueue.start(songs(4), index: 2);
      final next = queue.removeAt(0);
      expect(next.index, 1);
      expect(next.current?.id, 2);
    });

    test('reorder keeps the same track current', () {
      final queue = PlayQueue.start(songs(4), index: 1);
      final next = queue.reorder(0, 3);
      expect(next.current?.id, 1);
      expect(next.songs.map((s) => s.id).toList(), [1, 2, 3, 0]);
    });

    test('appendAll ignores duplicates', () {
      final queue = PlayQueue.start(songs(2)).appendAll(songs(4));
      expect(queue.length, 4);
      expect(queue.songs.map((s) => s.id).toList(), [0, 1, 2, 3]);
    });

    test('playNext inserts right after the current track', () {
      final queue = PlayQueue.start(songs(3), index: 0).playNext(song(9));
      expect(queue.songs.map((s) => s.id).toList(), [0, 9, 1, 2]);
      expect(queue.current?.id, 0);
      expect(queue.nextSong?.id, 9);
    });

    test('jumpToSong selects the matching track', () {
      final queue = PlayQueue.start(songs(5)).jumpToSong(3);
      expect(queue.current?.id, 3);
      expect(queue.jumpToSong(99).current?.id, 3);
    });
  });

  group('PlayQueue shuffle', () {
    test('keeps every song and the current cursor anchored', () {
      final queue = PlayQueue.start(
        songs(20),
        index: 5,
        random: Random(7),
      );
      final shuffled = queue.setShuffle(ShuffleMode.songs);

      expect(shuffled.length, 20);
      expect(shuffled.current?.id, 5);
      expect(shuffled.shuffle, ShuffleMode.songs);
      expect(
        shuffled.songs.map((s) => s.id).toSet(),
        queue.songs.map((s) => s.id).toSet(),
      );
      expect(shuffled.index, 0);
    });

    test('turning shuffle off restores the added order', () {
      final original = songs(10);
      final queue = PlayQueue.start(original, index: 3, random: Random(3));
      final shuffled = queue.setShuffle(ShuffleMode.songs);
      final restored = shuffled.setShuffle(ShuffleMode.off);

      expect(restored.songs.map((s) => s.id).toList(),
          original.map((s) => s.id).toList());
      expect(restored.current?.id, 3);
      expect(restored.shuffle, ShuffleMode.off);
    });
  });
}
