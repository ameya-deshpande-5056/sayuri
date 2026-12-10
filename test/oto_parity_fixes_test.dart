import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/albums/presentation/albums_page.dart';
import 'package:sayuri/features/artists/presentation/artists_page.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/settings/presentation/customization_settings_section.dart';
import 'package:sayuri/features/settings/presentation/now_playing_settings_section.dart';
import 'package:sayuri/features/settings/presentation/themes_colors_section.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/player/data/queue.dart';
import 'package:sayuri/features/shell/presentation/collection_menus.dart';
import 'package:sayuri/features/shell/presentation/library_shell.dart';
import 'package:sayuri/features/shell/presentation/selection.dart';

SongDraft _draft(int i, {String album = 'Album A', String artist = 'Artist A'}) {
  return SongDraft(
    path: '/music/$album/track_$i.flac',
    title: 'Track $i',
    artist: artist,
    album: album,
    albumArtist: artist,
    trackNumber: i,
    duration: const Duration(minutes: 3),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Database & queue batch operations', () {
    test('songsByIds chunks queries beyond 999 bind parameters', () async {
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await db.upsertSongs([for (var i = 1; i <= 1050; i++) _draft(i)]);
      final all = await db.songs();
      expect(all.length, 1050);

      final fetched = await db.songsByIds([for (final s in all) s.id]);
      expect(fetched.length, 1050);
    });

    test('setFavorites and setSongsBlacklisted update in batch', () async {
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await db.upsertSongs([
        _draft(1, album: 'A1'),
        _draft(2, album: 'A1'),
        _draft(3, album: 'A2'),
      ]);
      final all = await db.songs();
      final a1 = all.where((s) => s.album == 'A1').toList();

      await db.setFavorites([for (final s in a1) s.id], true);
      final afterFav = await db.songs();
      expect(
        afterFav.where((s) => s.isFavorite).map((s) => s.title).toSet(),
        {'Track 1', 'Track 2'},
      );

      await db.setSongsBlacklisted([for (final s in a1) s.path], true);
      await db.removeSongsByPaths([for (final s in a1) s.path]);
      final remaining = await db.songs();
      expect(remaining.map((s) => s.title).toList(), ['Track 3']);
      final blacklisted = await db.blacklistedSongs();
      expect(blacklisted, {'/music/A1/track_1.flac', '/music/A1/track_2.flac'});
    });

    test('PlayQueue.refreshSongs updates metadata and drops deleted tracks', () {
      const s1 = Song(
        id: 1,
        path: '/a/1.mp3',
        title: 'One',
        duration: Duration(minutes: 3),
        isFavorite: false,
      );
      const s2 = Song(
        id: 2,
        path: '/a/2.mp3',
        title: 'Two',
        duration: Duration(minutes: 3),
        isFavorite: false,
      );
      final queue = PlayQueue.start([s1, s2], index: 1);
      final refreshed = queue.refreshSongs({
        2: s2.copyWith(isFavorite: true, title: 'Two (Edited)'),
      });
      expect(refreshed.length, 1);
      expect(refreshed.index, 0);
      expect(refreshed.current?.isFavorite, isTrue);
      expect(refreshed.current?.title, 'Two (Edited)');
    });

    test('LibraryActions.blacklistAlbum bumps libraryRevisionProvider once',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await db.upsertSongs([
        _draft(1, album: 'TargetAlbum'),
        _draft(2, album: 'TargetAlbum'),
        _draft(3, album: 'OtherAlbum'),
      ]);

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      var bumps = 0;
      container.listen(libraryRevisionProvider, (_, __) => bumps++);

      final albums = await db.albums();
      final target = albums.firstWhere((a) => a.name == 'TargetAlbum');
      final paths =
          await container.read(libraryActionsProvider).blacklistAlbum(target);

      expect(paths.length, 2);
      expect(bumps, 1);
      final remaining = await db.songs();
      expect(remaining.map((s) => s.album).toList(), ['OtherAlbum']);
    });
  });

  group('Context menus, selection toolbar & drawer widgets', () {
    testWidgets('AlbumMenuSheet renders album actions including Edit album tags and Blacklist album',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.upsertSongs([_draft(1), _draft(2)]);
      final albums = await db.albums();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: AlbumMenuSheet(album: albums.first),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Album A'), findsOneWidget);
      expect(find.text('Edit album tags'), findsOneWidget);
      expect(find.text('Blacklist album'), findsOneWidget);
      expect(find.text('Delete from device'), findsOneWidget);
    });

    testWidgets('ArtistMenuSheet renders artist actions', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: ArtistMenuSheet(name: 'Artist A', songCount: 2),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Artist A'), findsOneWidget);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Choose artwork'), findsOneWidget);
      expect(find.text('Delete from device'), findsOneWidget);
    });

    testWidgets('SelectionScopeAppBar selects only scoped songs',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      const scopedSongs = [
        Song(
          id: 10,
          path: '/a/10.mp3',
          title: 'S10',
          duration: Duration(minutes: 3),
        ),
        Song(
          id: 11,
          path: '/a/11.mp3',
          title: 'S11',
          duration: Duration(minutes: 3),
        ),
      ];

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);
      container.read(selectionProvider.notifier).toggle(10);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(
              appBar: SelectionScopeAppBar(songs: scopedSongs),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('1 selected'), findsOneWidget);
      await tester.tap(find.byTooltip('Select all'));
      await tester.pumpAndSettle();

      expect(container.read(selectionProvider), {10, 11});
      expect(find.text('2 selected'), findsOneWidget);
    });

    testWidgets('SayuriDrawer renders Library, Playing queue, and Scan media',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: SayuriDrawer(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Sayuri'), findsOneWidget);
      expect(find.text('Library'), findsOneWidget);
      expect(find.text('Playing queue'), findsOneWidget);
      expect(find.text('Scan media'), findsOneWidget);
    });

    testWidgets('AlbumsPage shows 3-dot menu button and supports long-press multi-select',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.upsertSongs([
        _draft(1, album: 'Album One', artist: 'Artist One'),
        _draft(2, album: 'Album Two', artist: 'Artist Two'),
      ]);

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: AlbumsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Album options'), findsNWidgets(2));

      await tester.longPress(find.text('Album One'));
      await tester.pumpAndSettle();
      expect(container.read(albumSelectionProvider).length, 1);

      await tester.tap(find.text('Album Two'));
      await tester.pumpAndSettle();
      expect(container.read(albumSelectionProvider).length, 2);
    });

    testWidgets('ArtistsPage has no 3-dot menu and supports long-press multi-select',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final db = SayuriDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await db.upsertSongs([
        _draft(1, album: 'Album One', artist: 'Artist One'),
        _draft(2, album: 'Album Two', artist: 'Artist Two'),
      ]);

      final container = ProviderContainer(overrides: [
        databaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: ArtistsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.more_vert_rounded), findsNothing);

      await tester.longPress(find.text('Artist One'));
      await tester.pumpAndSettle();
      expect(container.read(artistSelectionProvider), {'Artist One'});

      await tester.tap(find.text('Artist Two'));
      await tester.pumpAndSettle();
      expect(
        container.read(artistSelectionProvider),
        {'Artist One', 'Artist Two'},
      );
    });

    testWidgets('ThemesColorsBody switches palette tabs and applies swatch',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: ThemesColorsBody()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Themes & Colors'), findsOneWidget);
      expect(find.text('Use system Material You'), findsOneWidget);
      expect(find.text('Oto Custom'), findsOneWidget);

      final tab = find.text('Vibrant');
      await tester.scrollUntilVisible(
        tab,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(tab);
      await tester.pumpAndSettle();
      final swatch = find.byKey(const ValueKey('swatch-vibrant-340'));
      await tester.scrollUntilVisible(
        swatch,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(swatch);
      await tester.pumpAndSettle();

      final updated = container.read(settingsProvider);
      expect(updated.dynamicColor, isFalse);
      expect(updated.paletteVariant.name, 'vibrant');
    });

    testWidgets('NowPlayingSettingsBody opens theme picker dialog and selects theme',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: NowPlayingSettingsBody()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Now playing'), findsOneWidget);
      expect(find.text('Show song info'), findsOneWidget);
      expect(find.text('Extra controls'), findsOneWidget);

      await tester.tap(find.text('Now Playing Theme'));
      await tester.pumpAndSettle();

      expect(find.text('Choose how the now-playing screen looks'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('np-theme-gradientBlur')));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).nowPlayingTheme, 'gradientBlur');
    });

    testWidgets('CustomizationSettingsBody opens Tab bar and Home rows editors',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ]);
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: CustomizationSettingsBody()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Customization'), findsOneWidget);
      expect(find.text('Manage bottom tabs'), findsOneWidget);
      expect(find.text('Manage home rows'), findsOneWidget);
      expect(find.text('Show See all button'), findsOneWidget);

      await tester.tap(find.text('Manage bottom tabs'));
      await tester.pumpAndSettle();
      expect(find.text('Tab bar'), findsOneWidget);
      expect(find.text('IN YOUR BAR'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Manage home rows'));
      await tester.pumpAndSettle();
      expect(find.text('Home rows'), findsOneWidget);
      expect(find.text('IN YOUR HOME'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });
  });
}
