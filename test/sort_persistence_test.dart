import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProviderContainer _container(SharedPreferences preferences,
        {SayuriDatabase? database}) =>
    ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        if (database != null) databaseProvider.overrideWithValue(database),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sort settings persistence (G8)', () {
    test('every sort choice round-trips through the settings JSON', () {
      final settings = AppSettings(
        songsSort: SongsSort.mostPlayed,
        albumSort: CollectionSort.songCount,
        artistSort: CollectionSort.songCount,
        genreSort: CollectionSort.songCount,
        folderSort: CollectionSort.songCount,
        playlistSort: PlaylistSort.name,
      );
      final restored = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, Object?>,
      );
      expect(restored.songsSort, SongsSort.mostPlayed);
      expect(restored.albumSort, CollectionSort.songCount);
      expect(restored.artistSort, CollectionSort.songCount);
      expect(restored.genreSort, CollectionSort.songCount);
      expect(restored.folderSort, CollectionSort.songCount);
      expect(restored.playlistSort, PlaylistSort.name);
    });

    test('an older settings blob keeps the defaults', () {
      final restored = AppSettings.fromJson(const {'themeMode': 'dark'});
      expect(restored.songsSort, SongsSort.title);
      expect(restored.albumSort, CollectionSort.name);
      expect(restored.artistSort, CollectionSort.name);
      expect(restored.genreSort, CollectionSort.name);
      expect(restored.folderSort, CollectionSort.name);
      expect(restored.playlistSort, PlaylistSort.recentlyUpdated);
    });

    test('an unknown sort name falls back instead of throwing', () {
      final restored = AppSettings.fromJson(
        const {'songsSort': 'byVibes', 'playlistSort': 'byVibes'},
      );
      expect(restored.songsSort, SongsSort.title);
      expect(restored.playlistSort, PlaylistSort.recentlyUpdated);
    });

    test('a choice survives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();

      final first = _container(preferences);
      first.read(sortActionsProvider).songs(SongsSort.mostPlayed);
      first.read(sortActionsProvider).folders(CollectionSort.songCount);
      first.read(sortActionsProvider).playlists(PlaylistSort.songCount);
      expect(first.read(songsSortProvider), SongsSort.mostPlayed);
      first.dispose();

      // A second container reads the same preferences, like a relaunched app.
      final second = _container(preferences);
      addTearDown(second.dispose);
      expect(second.read(songsSortProvider), SongsSort.mostPlayed);
      expect(second.read(folderSortProvider), CollectionSort.songCount);
      expect(second.read(playlistSortProvider), PlaylistSort.songCount);
      expect(
        preferences.getString(settingsPreferenceKey),
        contains('"songsSort":"mostPlayed"'),
      );
    });
  });

  group('folder ordering', () {
    const folders = [
      LibraryFolder(path: '/music/beta', name: 'beta', songCount: 12, childCount: 0),
      LibraryFolder(path: '/music/Alpha', name: 'Alpha', songCount: 9, childCount: 0),
    ];

    test('by name is case-insensitive', () {
      expect(
        sortFolders(folders, CollectionSort.name).map((f) => f.name),
        ['Alpha', 'beta'],
      );
    });

    test('by song count is descending', () {
      expect(
        sortFolders(folders, CollectionSort.songCount).map((f) => f.name),
        ['beta', 'Alpha'],
      );
    });

    test('does not reorder the caller list', () {
      sortFolders(folders, CollectionSort.songCount);
      expect(folders.first.name, 'beta');
    });
  });

  group('playlist ordering', () {
    final playlists = [
      Playlist(
        id: 1,
        name: 'Zed',
        songCount: 5,
        updatedAt: DateTime(2026, 1, 1),
      ),
      Playlist(
        id: 2,
        name: 'Alpha',
        songCount: 1,
        updatedAt: DateTime(2026, 3, 1),
      ),
      Playlist(
        id: 3,
        name: 'Pinned',
        songCount: 2,
        isFavorite: true,
        updatedAt: DateTime(2020, 1, 1),
      ),
    ];

    test('pinned playlists stay first in every order', () {
      for (final sort in PlaylistSort.values) {
        expect(
          sortPlaylists(playlists, sort).first.name,
          'Pinned',
          reason: '${sort.name} should keep the pinned playlist first',
        );
      }
    });

    test('orders by name, song count or last update', () {
      expect(
        sortPlaylists(playlists, PlaylistSort.name).map((p) => p.name),
        ['Pinned', 'Alpha', 'Zed'],
      );
      expect(
        sortPlaylists(playlists, PlaylistSort.songCount).map((p) => p.name),
        ['Pinned', 'Zed', 'Alpha'],
      );
      expect(
        sortPlaylists(playlists, PlaylistSort.recentlyUpdated)
            .map((p) => p.name),
        ['Pinned', 'Alpha', 'Zed'],
      );
    });

    test('the playlists provider applies the saved order', () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      final container = _container(preferences, database: database);
      addTearDown(container.dispose);

      await database.createPlaylist('Bravo');
      await database.createPlaylist('Alpha');
      container.read(sortActionsProvider).playlists(PlaylistSort.name);

      final result = await container.read(regularPlaylistsProvider.future);
      expect(result.map((p) => p.name), ['Alpha', 'Bravo']);
    });
  });
}
