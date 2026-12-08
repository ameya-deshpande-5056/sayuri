import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';

SongDraft draft(
  String name, {
  String artist = 'Artist',
  String? albumArtist,
  String album = 'Album',
  String? composer,
  String? releaseType,
  String? artwork,
}) =>
    SongDraft(
      path: '/music/$name.mp3',
      title: name,
      artist: artist,
      albumArtist: albumArtist ?? artist,
      album: album,
      composer: composer,
      releaseType: releaseType,
      duration: const Duration(minutes: 3),
      artworkPath: artwork,
    );

void main() {
  late SayuriDatabase database;

  setUp(() => database = SayuriDatabase.memory());
  tearDown(() async => database.close());

  test('composer and release type survive the upsert (schema v3)', () async {
    await database.upsertSong(
      draft('One', composer: 'A. Composer', releaseType: 'Single'),
    );
    final song = (await database.songs()).single;
    expect(song.composer, 'A. Composer');
    expect(song.releaseType, 'Single');
  });

  test('artwork overrides are stored, replaced and removed', () async {
    await database.setArtworkOverride('album', 'LP\u0000A', '/a.jpg');
    expect(await database.artworkOverrides(), {'album:LP\u0000A': '/a.jpg'});

    await database.setArtworkOverride('album', 'LP\u0000A', '/b.jpg');
    expect((await database.artworkOverrides())['album:LP\u0000A'], '/b.jpg');

    await database.setArtworkOverride('album', 'LP\u0000A', null);
    expect(await database.artworkOverrides(), isEmpty);
  });

  test('playlist songs cannot be duplicated by the add path', () async {
    final a = await database.upsertSong(draft('A'));
    final b = await database.upsertSong(draft('B'));
    final playlist = await database.createPlaylist('Mix');
    await database.addToPlaylist(playlist, [a, b, a]);

    expect(
      (await database.playlistSongs(playlist)).map((s) => s.title),
      ['A', 'B'],
    );
    // The dedupe action stays a no-op for a clean playlist and is safe to run.
    expect(await database.removeDuplicatePlaylistSongs(playlist), 0);
    expect(await database.playlistSongs(playlist), hasLength(2));
  });

  test('album artists group albums and honour includeSingles', () async {
    await database.upsertSong(draft('A1', albumArtist: 'Band', album: 'First'));
    await database.upsertSong(draft('A2', albumArtist: 'Band', album: 'First'));
    await database.upsertSong(
      draft('A3', albumArtist: 'Band', album: 'Second'),
    );
    await database.upsertSong(draft('Solo', albumArtist: 'Solo', album: 'One'));

    final all = await database.albumArtists();
    final band = all.firstWhere((a) => a.name == 'Band');
    expect(band.albumCount, 2);
    expect(band.songCount, 3);
    expect(all.map((a) => a.name), contains('Solo'));

    final withoutSingles = await database.albumArtists(includeSingles: false);
    expect(withoutSingles.map((a) => a.name), isNot(contains('Solo')));
  });

  test('removing songs also drops them from playlists', () async {
    final a = await database.upsertSong(draft('A'));
    final b = await database.upsertSong(draft('B'));
    final playlist = await database.createPlaylist('Mix');
    await database.addToPlaylist(playlist, [a, b]);

    await database.removeSongs([a]);
    final remaining = await database.playlistSongs(playlist);
    expect(remaining.map((s) => s.title), ['B']);
    expect(await database.songs(), hasLength(1));
  });
}
