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

  test('imports a PLS playlist (G7)', () async {
    await database.upsertSong(_draft('One', '${temp.path}/One.flac'));
    await database.upsertSong(_draft('Two', '${temp.path}/Two.flac'));
    final source = File('${temp.path}/mix.pls')
      ..writeAsStringSync('''[playlist]
File2=Two.flac
Title2=Two
File1=One.flac
Title1=One
NumberOfEntries=2
Version=2
''');

    final result = await PlaylistImportExport.importPlaylist(
      database,
      source.path,
      'PLS mix',
      baseDir: temp.path,
    );

    expect(result.$2, 2);
    final songs = await database.playlistSongs(result.$1);
    // PLS entries are ordered by their FileN index, not by file order.
    expect(songs.map((song) => song.title), ['One', 'Two']);
  });

  test('round trips a playlist through PLS', () async {
    final id = await database.upsertSong(_draft('One', '${temp.path}/One.mp3'));
    final playlistId = await database.createPlaylist('PLS round trip');
    await database.addToPlaylist(playlistId, [id]);

    final destination = '${temp.path}/round-trip.pls';
    await PlaylistImportExport.exportPlaylist(database, playlistId, destination);

    final text = await File(destination).readAsString();
    expect(text, contains('[playlist]'));
    expect(text, contains('File1=${temp.path}/One.mp3'));
    expect(text, contains('Title1=One'));
    expect(text, contains('NumberOfEntries=1'));

    final imported = await PlaylistImportExport.importPlaylist(
      database,
      destination,
      'Imported PLS',
    );
    expect(imported.$2, 1);
  });

  test('imports a real-world PLS with gaps in the FileN indices', () async {
    await database.upsertSong(_draft('One', '${temp.path}/One.flac'));
    await database.upsertSong(_draft('Two', '${temp.path}/Two.flac'));
    final source = File('${temp.path}/real-world.pls')
      ..writeAsStringSync('''[playlist]
; written by another player, entries are sparse
File5=Two.flac
Title5=Two (Live)
Length5=201
File2=One.flac
Title2=One
Length2=180
File9=Missing.flac
Title9=Not in library
NumberOfEntries=3
Version=2
''');

    final result = await PlaylistImportExport.importPlaylist(
      database,
      source.path,
      'Real world',
      baseDir: temp.path,
    );

    // Two of three entries exist in the library, and FileN order wins over
    // the order lines appear in the file.
    expect(result.$2, 2);
    final songs = await database.playlistSongs(result.$1);
    expect(songs.map((song) => song.title), ['One', 'Two']);
  });

  test('PLS export round-trips several songs in order', () async {
    final first = await database.upsertSong(
      _draft('One, with a comma', '${temp.path}/One.flac'),
    );
    final second = await database.upsertSong(
      _draft('Two', '${temp.path}/Two.flac'),
    );
    final playlistId = await database.createPlaylist('PLS multi');
    await database.addToPlaylist(playlistId, [second, first]);

    final destination = '${temp.path}/multi.pls';
    await PlaylistImportExport.exportPlaylist(database, playlistId, destination);
    final text = await File(destination).readAsString();
    expect(text, contains('NumberOfEntries=2'));
    expect(text, contains('Title1=Two'));
    expect(text, contains('Title2=One, with a comma'));

    final imported = await PlaylistImportExport.importPlaylist(
      database,
      destination,
      'PLS imported',
    );
    expect(imported.$2, 2);
    final songs = await database.playlistSongs(imported.$1);
    expect(songs.map((song) => song.title), ['Two', 'One, with a comma']);
  });

  test('plain M3U import still works without EXTINF lines', () async {
    await database.upsertSong(_draft('One', '${temp.path}/One.mp3'));
    await database.upsertSong(_draft('Two', '${temp.path}/Two.mp3'));
    final source = File('${temp.path}/plain.m3u')
      ..writeAsStringSync('\n# a comment\nOne.mp3\n\nTwo.mp3\n');

    final result = await PlaylistImportExport.importPlaylist(
      database,
      source.path,
      'Plain M3U',
      baseDir: temp.path,
    );

    expect(result.$2, 2);
    final songs = await database.playlistSongs(result.$1);
    expect(songs.map((song) => song.title), ['One', 'Two']);
  });

  test('detects the format from the file extension', () {
    expect(PlaylistImportExport.formatFor('mix.pls'), PlaylistFormat.pls);
    expect(PlaylistImportExport.formatFor('mix.PLS'), PlaylistFormat.pls);
    expect(PlaylistImportExport.formatFor('mix.m3u'), PlaylistFormat.m3u8);
    expect(PlaylistImportExport.formatFor('mix.m3u8'), PlaylistFormat.m3u8);
  });

  test('URL-decodes file:// URIs during M3U8 parsing and import', () async {
    final songPath = '${temp.path}/My Song (Live).mp3';
    await database.upsertSong(_draft('My Song (Live)', songPath));
    final fileUri = Uri.file(songPath).toString();
    final source = File('${temp.path}/encoded.m3u8')
      ..writeAsStringSync('#EXTM3U\n$fileUri\n');

    final parsed = PlaylistImportExport.readPathsFromText(
      '#EXTM3U\nfile:///music/My%20Song%20(Live).mp3\n',
      format: PlaylistFormat.m3u8,
    );
    expect(parsed, ['/music/My Song (Live).mp3']);

    final result = await PlaylistImportExport.importPlaylist(
      database,
      source.path,
      'Encoded',
    );
    expect(result.$2, 1);
    final songs = await database.playlistSongs(result.$1);
    expect(songs.single.path, songPath);
  });
}
