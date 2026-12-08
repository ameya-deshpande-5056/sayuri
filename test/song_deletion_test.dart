import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/library/data/song_deletion.dart';

Song song(int id, String name) => Song(
      id: id,
      path: '/music/$name.mp3',
      title: name,
      artist: 'Artist',
      album: 'Album',
      duration: const Duration(minutes: 3),
    );

void main() {
  test('deletes files and drops the songs from the library', () async {
    final database = SayuriDatabase.memory();
    addTearDown(database.close);
    final a = await database.upsertSong(
      const SongDraft(path: '/music/A.mp3', title: 'A'),
    );
    final b = await database.upsertSong(
      const SongDraft(path: '/music/B.mp3', title: 'B'),
    );

    final service = SongDeletionService(
      database,
      deleteFile: (s) async => s.id != b,
    );
    final report = await service.deleteSongs([song(a, 'A'), song(b, 'B')]);

    expect(report.deleted, 1);
    expect(report.hasFailures, isTrue);
    expect(report.failed.single.song.id, b);
    final remaining = await database.songs();
    expect(remaining.map((s) => s.title), ['B']);
  });

  test('a throwing delete is reported, not fatal', () async {
    final database = SayuriDatabase.memory();
    addTearDown(database.close);
    final service = SongDeletionService(
      database,
      deleteFile: (s) async => throw StateError('locked'),
    );
    final report = await service.deleteSongs([song(1, 'A')]);
    expect(report.deleted, 0);
    expect(report.failed.single.error, contains('locked'));
  });
}
