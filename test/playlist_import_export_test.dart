import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/playlists/data/playlist_import_export.dart';

SongDraft _draft(String title, String path) => SongDraft(
      path: path,
      title: title,
      artist: 'Artist',
      albumArtist: 'Artist',
      album: 'Album',
      genre: 'Rock',
      trackNumber: 1,
      duration: const Duration(minutes: 3),
      sizeBytes: 1024,
      format: 'mp3',
    );

void main() {
  late SayuriDatabase database;
  late Directory temp;

  setUp(() async {
    database = SayuriDatabase.memory();
    temp = await Directory.systemTemp.createTemp('sayuri_m3u_test');
  });

  tearDown(() async {
    await database.close();
    await temp.delete(recursive: true);
  });

  test('imports an M3U and creates a playlist with matching library songs', () async {
    await database.upsertSong(_draft('One', '${temp.path}/One.mp3'));
    await database.upsertSong(_draft('Two', '${temp.path}/Two.mp3'));
    final source = File('${temp.path}/mix.m3u8')
      ..writeAsStringSync('#EXTM3U\n${temp.path}/Two.mp3\nmissing.mp3\n${temp.path}/One.mp3\n');

    final result = await PlaylistImportExport.importM3u8(
      database,
      source.path,
      'Mix',
      baseDir: temp.path,
    );

    expect(result.$2, 2);
    final songs = await database.playlistSongs(result.$1);
    expect(songs.map((song) => song.title), ['Two', 'One']);
  });

  test('round trips a playlist through M3U8', () async {
    final id = await database.upsertSong(_draft('One', '${temp.path}/One.mp3'));
    final playlistId = await database.createPlaylist('Round trip');
    await database.addToPlaylist(playlistId, [id]);

    final destination = '${temp.path}/round-trip.m3u8';
    await PlaylistImportExport.exportPlaylist(database, playlistId, destination);

    final text = await File(destination).readAsString();
    expect(text, contains('#EXTM3U'));
    expect(text, contains('${temp.path}/One.mp3'));
    expect(text, contains('One - Artist'));
  });
}
