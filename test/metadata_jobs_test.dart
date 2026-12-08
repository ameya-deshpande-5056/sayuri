import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/playlists/data/mediastore_playlist_import.dart';
import 'package:sayuri/features/tags/data/metadata_backfill.dart';

SongDraft draft(String name, {String album = 'Album'}) => SongDraft(
      path: '/music/$name.mp3',
      title: name,
      artist: 'Artist',
      album: album,
      duration: const Duration(minutes: 3),
    );

void main() {
  group('metadata backfill (G44)', () {
    test('fills only albums without artwork, for every song', () async {
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      await database.upsertSong(draft('A1', album: 'Needs art'));
      await database.upsertSong(draft('A2', album: 'Needs art'));
      await database.upsertSong(
        SongDraft(
          path: '/music/B.mp3',
          title: 'B',
          album: 'Has art',
          artworkPath: '/art.jpg',
        ),
      );

      final resolved = <String>[];
      final job = MetadataBackfill(
        database: database,
        resolveArtwork: (album) async {
          resolved.add(album.name);
          return '/new-art.jpg';
        },
      );

      expect(await job.fillMissingArtwork(), 1);
      expect(resolved, ['Needs art']);
      final songs = await database.songs();
      for (final song in songs.where((s) => s.album == 'Needs art')) {
        expect(song.artworkPath, '/new-art.jpg');
      }
      expect(
        songs.firstWhere((s) => s.album == 'Has art').artworkPath,
        '/art.jpg',
      );
    });

    test('a resolver that fails or returns null leaves the album alone',
        () async {
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      await database.upsertSong(draft('A1'));
      final job = MetadataBackfill(
        database: database,
        resolveArtwork: (album) async => throw Exception('offline'),
      );
      expect(await job.fillMissingArtwork(), 0);
      expect((await database.songs()).single.artworkPath, isNull);
    });
  });

  group('MediaStore playlist import (G46)', () {
    test('creates playlists from known paths and skips duplicates', () async {
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      await database.upsertSong(draft('A', album: 'One'));
      await database.upsertSong(draft('B', album: 'Two'));
      await database.createPlaylist('Existing');

      final created = await MediaStorePlaylistImport.importAll(database, [
        {
          'name': 'Road trip',
          'members': ['/music/A.mp3', '/music/B.mp3', '/music/missing.mp3'],
        },
        {'name': 'Existing', 'members': ['/music/A.mp3']},
        {'name': 'Empty', 'members': <String>[]},
        {'name': '  ', 'members': ['/music/A.mp3']},
      ]);

      expect(created, hasLength(1));
      expect(created.single.name, 'Road trip');
      expect(created.single.songs, 2);
      final playlists = await database.playlists();
      expect(playlists.map((p) => p.name), containsAll(['Existing', 'Road trip']));
      final imported = playlists.firstWhere((p) => p.name == 'Road trip');
      expect(imported.songCount, 2);
    });
  });
}
