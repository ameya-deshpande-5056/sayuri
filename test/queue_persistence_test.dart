import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/player/data/queue.dart';
import 'package:sayuri/features/player/data/queue_persistence.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('PersistedQueueSnapshot round-trips and rejects corrupt payloads', () {
    const snap = PersistedQueueSnapshot(
      songIds: [10, 20, 30],
      index: 1,
      repeat: RepeatMode.all,
      shuffle: ShuffleMode.songs,
      positionMs: 42500,
      sourceLabel: 'Favourites',
    );
    final decoded = PersistedQueueSnapshot.decode(snap.encode());
    expect(decoded, isNotNull);
    expect(decoded!.songIds, [10, 20, 30]);
    expect(decoded.index, 1);
    expect(decoded.repeat, RepeatMode.all);
    expect(decoded.shuffle, ShuffleMode.songs);
    expect(decoded.positionMs, 42500);
    expect(decoded.sourceLabel, 'Favourites');

    expect(PersistedQueueSnapshot.decode(null), isNull);
    expect(PersistedQueueSnapshot.decode('not json'), isNull);
    expect(PersistedQueueSnapshot.decode('{"songIds": []}'), isNull);
  });

  test('PlayerController restores queue, modes and position lazily on start',
      () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final id1 = await db.upsertSong(
      const SongDraft(
        path: '/music/a.mp3',
        title: 'Alpha',
        duration: Duration(minutes: 3),
      ),
    );
    final id2 = await db.upsertSong(
      const SongDraft(
        path: '/music/b.mp3',
        title: 'Beta',
        duration: Duration(minutes: 4),
      ),
    );

    const saved = PersistedQueueSnapshot(
      songIds: [0, 0, 0],
      index: 1,
      repeat: RepeatMode.one,
      shuffle: ShuffleMode.albums,
      positionMs: 65000,
      sourceLabel: 'My Playlist',
    );
    SharedPreferences.setMockInitialValues({
      persistedQueueKey: PersistedQueueSnapshot(
        songIds: [id1, id2, 9999], // 9999 was deleted
        index: saved.index,
        repeat: saved.repeat,
        shuffle: saved.shuffle,
        positionMs: saved.positionMs,
        sourceLabel: saved.sourceLabel,
      ).encode(),
    });
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(container.dispose);

    // Read controller to trigger lazy restore, then allow DB query to resolve.
    container.read(playerControllerProvider);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final state = container.read(playerControllerProvider);
    expect(state.playing, isFalse);
    expect(state.queue.songs.map((s) => s.id).toList(), [id1, id2]);
    expect(state.queue.index, 1);
    expect(state.repeat, RepeatMode.one);
    expect(state.shuffle, ShuffleMode.albums);
    expect(state.position, const Duration(milliseconds: 65000));
    expect(state.source.label, 'My Playlist');
  });

  test('QueuePersistence clears saved snapshot when requested', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final persistence = QueuePersistence(prefs);

    await persistence.save(
      const PersistedQueueSnapshot(
        songIds: [1, 2],
        index: 0,
        repeat: RepeatMode.off,
        shuffle: ShuffleMode.off,
        positionMs: 1200,
      ),
    );
    expect(persistence.load(), isNotNull);

    await persistence.clear();
    expect(persistence.load(), isNull);
  });
}
