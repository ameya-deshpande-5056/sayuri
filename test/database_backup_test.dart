import 'dart:convert';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/features/backup/data/backup_service.dart';

SongDraft draft(
  String name, {
  String? artist,
  String? album,
  String? genre,
  int? track,
  Duration duration = const Duration(minutes: 3),
}) =>
    SongDraft(
      path: '/music/$name.mp3',
      title: name,
      artist: artist ?? 'Artist',
      albumArtist: artist ?? 'Artist',
      album: album ?? 'Album',
      genre: genre ?? 'Rock',
      trackNumber: track ?? 1,
      duration: duration,
      sizeBytes: 1024 * 1024,
      format: 'mp3',
    );

void main() {
  late SayuriDatabase database;

  setUp(() {
    database = SayuriDatabase.memory();
  });

  tearDown(() async {
    await database.close();
  });

  test('upsert indexes a song and updates it in place', () async {
    final id = await database.upsertSong(draft('One'));
    expect(id, greaterThan(0));
    expect(await database.songs(), hasLength(1));

    final again = await database.upsertSong(
      SongDraft(
        path: '/music/One.mp3',
        title: 'One renamed',
        artist: 'Other artist',
        albumArtist: 'Other artist',
        album: 'Album',
        genre: 'Rock',
        trackNumber: 1,
        duration: const Duration(minutes: 3),
        format: 'mp3',
      ),
    );
    expect(again, id);
    final songs = await database.songs();
    expect(songs, hasLength(1));
    expect(songs.single.title, 'One renamed');
    expect(songs.single.duration, const Duration(minutes: 3));
  });

  test('groups albums, artists and genres', () async {
    await database.upsertSong(draft('A', artist: 'Amy', album: 'First'));
    await database.upsertSong(draft('B', artist: 'Amy', album: 'First', track: 2));
    await database.upsertSong(draft('C', artist: 'Ben', album: 'Second', genre: 'Jazz, Soul'));

    final albums = await database.albums();
    expect(albums, hasLength(2));
    final first = albums.firstWhere((album) => album.name == 'First');
    expect(first.songCount, 2);
    expect(first.songIds, hasLength(2));

    final artists = await database.artists();
    expect(artists.map((a) => a.name), containsAll(['Amy', 'Ben']));
    expect(artists.firstWhere((a) => a.name == 'Amy').songCount, 2);

    final genres = await database.genres();
    expect(genres.map((g) => g.name), containsAll(['Rock', 'Jazz', 'Soul']));
  });

  test('favourites and play events accumulate', () async {
    final id = await database.upsertSong(draft('One'));
    await database.setFavorite(id, true);
    final favorites = await database.songs(where: 'is_favorite = 1');
    expect(favorites, hasLength(1));

    await database.recordPlay(id, listened: const Duration(minutes: 2), completed: true);
    await database.recordPlay(id, listened: const Duration(seconds: 20), completed: false);
    await database.recordSkip(id);

    final song = await database.song(id);
    expect(song!.playCount, 2);
    expect(song.skipCount, 1);
    expect(song.lastPlayed, isNotNull);

    final events = await database.eventsSince(DateTime.fromMillisecondsSinceEpoch(0));
    expect(events, hasLength(2));
    expect(events.first.listened, const Duration(minutes: 2));
  });

  test('playlists add, reorder and remove songs', () async {
    final a = await database.upsertSong(draft('A'));
    final b = await database.upsertSong(draft('B'));
    final c = await database.upsertSong(draft('C'));
    final playlistId = await database.createPlaylist('Evening');

    await database.addToPlaylist(playlistId, [a, b, c]);
    expect((await database.playlistSongs(playlistId)).map((s) => s.title),
        ['A', 'B', 'C']);

    await database.reorderPlaylist(playlistId, [c, a, b]);
    expect((await database.playlistSongs(playlistId)).map((s) => s.title),
        ['C', 'A', 'B']);

    await database.removeFromPlaylist(playlistId, a);
    expect((await database.playlistSongs(playlistId)).map((s) => s.title),
        ['C', 'B']);

    final playlists = await database.playlists();
    expect(playlists.single.songCount, 2);
  });

  test('folder rules persist', () async {
    await database.setFolderBlacklisted('/music/live', true);
    await database.setFolderBlacklisted('/music/live', false);
    await database.setFolderBlacklisted('/music/audiobooks', true);
    final blacklist = await database.blacklistedFolders();
    expect(blacklist, {'/music/audiobooks'});
    await database.setFolderBlacklisted('/music/audiobooks', false);
    expect(await database.blacklistedFolders(), isEmpty);
  });

  group('backup', () {
    test('round-trips settings, playlists, pins and plays', () async {
      final service = BackupService(database: database);
      final a = await database.upsertSong(draft('A', album: 'Alpha'));
      final b = await database.upsertSong(draft('B', album: 'Beta'));
      final playlistId = await database.createPlaylist('Morning', description: 'Wake up');
      await database.addToPlaylist(playlistId, [a, b]);
      await database.setPlaylistFavorite(playlistId, true);
      await database.pin('album', 'Alpha');
      await database.setFavorite(a, true);
      await database.recordPlay(a, listened: const Duration(minutes: 3), completed: true);
      await database.setFolderBlacklisted('/music/audiobooks', true);

      final settings = AppSettings(
        themeMode: ThemeMode.dark,
        amoled: true,
        crossfadeMs: 3000,
        replayGainMode: ReplayGainMode.album,
        fadeDurationMs: 150,
      );
      final bundle = await service.export(settings);
      final encoded = bundle.encode();
      final decoded = BackupBundle.fromJson(
        (const JsonCodec().decode(encoded) as Map).cast<String, Object?>(),
      );

      expect(decoded.version, backupVersion);
      expect(decoded.settings.themeMode, ThemeMode.dark);
      expect(decoded.settings.amoled, isTrue);
      expect(decoded.settings.crossfadeMs, 3000);
      expect(decoded.settings.replayGainMode, ReplayGainMode.album);
      expect(decoded.playlists.single.name, 'Morning');
      expect(decoded.playlists.single.isFavorite, isTrue);
      expect(decoded.playlists.single.songPaths, hasLength(2));
      expect(decoded.pinnedItems.single.itemId, 'Alpha');
      expect(decoded.favorites, ['/music/A.mp3']);
      expect(decoded.playEvents.single.songPath, '/music/A.mp3');
      expect(decoded.folderRules['/music/audiobooks'], isTrue);
    });

    test('restoring merges into an empty library', () async {
      final service = BackupService(database: database);
      final a = await database.upsertSong(draft('A'));
      final playlistId = await database.createPlaylist('Morning');
      await database.addToPlaylist(playlistId, [a]);
      await database.pin('artist', 'Artist');
      final bundle = await service.export(AppSettings());

      final fresh = SayuriDatabase.memory();
      addTearDown(fresh.close);
      await fresh.upsertSong(draft('A'));
      await fresh.upsertSong(draft('B'));
      final report = await BackupService(database: fresh).restore(bundle);

      expect(report.playlists, 1);
      expect(report.missingSongs, 0);
      expect(report.pinnedItems, 1);
      final playlists = await fresh.playlists();
      expect(playlists.single.name, 'Morning');
      expect(playlists.single.songCount, 1);
      expect(await fresh.pinnedItems(), hasLength(1));
    });

    test('restoring merges into an empty library with non-const settings', () async {
      final service = BackupService(database: database);
      final a = await database.upsertSong(draft('A'));
      final playlistId = await database.createPlaylist('Morning');
      await database.addToPlaylist(playlistId, [a]);
      await database.pin('artist', 'Artist');
      final bundle = await service.export(AppSettings());

      final fresh = SayuriDatabase.memory();
      addTearDown(fresh.close);
      await fresh.upsertSong(draft('A'));
      await fresh.upsertSong(draft('B'));
      final report = await BackupService(database: fresh).restore(bundle);

      expect(report.playlists, 1);
      expect(report.missingSongs, 0);
      expect(report.pinnedItems, 1);
    });

    test('rejects a newer backup format', () {
      expect(
        () => BackupBundle.fromJson({'version': backupVersion + 1}),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('preserves playedAt, deduplicates on re-restore, and awaits folderRules',
        () async {
      await database.upsertSong(draft('A'));
      await database.setFolderBlacklisted('/music/unblocked', true);
      final originalTime = DateTime.utc(2022, 1, 15, 12, 0, 0);
      final bundle = BackupBundle(
        version: backupVersion,
        exportedAt: DateTime.utc(2026, 1, 1),
        settings: AppSettings(),
        playlists: const [
          BackupPlaylist(name: 'Morning', songPaths: ['/music/A.mp3']),
        ],
        pinnedItems: const [BackupPin(type: 'artist', itemId: 'Artist')],
        playEvents: [
          BackupPlayEvent(
            songPath: '/music/A.mp3',
            playedAt: originalTime,
            listenedMs: 180000,
            completed: true,
          ),
        ],
        favorites: const ['/music/A.mp3'],
        folderRules: const {
          '/music/blocked': true,
          '/music/unblocked': false,
        },
      );

      final service = BackupService(database: database);
      final first = await service.restore(bundle);
      final second = await service.restore(bundle);

      expect(first.playEvents, 1);
      expect(second.playEvents, 0);
      expect(await database.playlists(), hasLength(1));
      final events = await database.eventsSince(
        DateTime.fromMillisecondsSinceEpoch(0),
      );
      expect(events, hasLength(1));
      expect(
        events.single.playedAt.millisecondsSinceEpoch,
        originalTime.millisecondsSinceEpoch,
      );
      final rules = await database.folderRules();
      expect(rules['/music/blocked'], isTrue);
      expect(rules['/music/unblocked'], isFalse);
    });
  });
}
