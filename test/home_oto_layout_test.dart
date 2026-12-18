import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/home/presentation/home_page.dart';
import 'package:sayuri/features/home/presentation/home_section_page.dart';
import 'package:sayuri/features/player/data/player_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('HomePage renders Oto quick actions, hero cards, Top albums coverflow, and stats',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await db.upsertSongs([
      const SongDraft(
        path: '/music/a.flac',
        title: 'Get Wild',
        artist: 'TM NETWORK',
        album: 'Gift for Fanks',
        duration: Duration(minutes: 4),
      ),
      const SongDraft(
        path: '/music/b.flac',
        title: 'Abhi Abhi',
        artist: 'K.K.',
        album: 'Jism 2',
        duration: Duration(minutes: 5),
      ),
      const SongDraft(
        path: '/music/c.flac',
        title: 'Escape',
        artist: 'Raychell',
        album: 'RMX Collection',
        duration: Duration(minutes: 3),
      ),
    ]);
    final songs = await db.songs();
    for (final s in songs) {
      await db.recordPlay(
        s.id,
        listened: const Duration(minutes: 40),
        completed: true,
      );
    }

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );

    container.read(settingsProvider.notifier).update(
          (s) => s.copyWith(
            homeRows: [
              HomeRowKind.topSongs,
              HomeRowKind.topAlbums,
              HomeRowKind.topArtists,
            ],
          ),
        );
    addTearDown(container.dispose);

    container.read(settingsProvider.notifier).update(
          (s) => s.copyWith(
            homeRows: [
              HomeRowKind.shortcuts,
              HomeRowKind.forYou,
              HomeRowKind.dailyMixes,
              HomeRowKind.onRepeatSongs,
              HomeRowKind.topAlbums,
              HomeRowKind.recentAlbums,
              HomeRowKind.listeningStats,
            ],
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: HomePage()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('History'), findsOneWidget);
    expect(find.text('Favorites'), findsOneWidget);
    expect(find.text('Most played'), findsOneWidget);
    expect(find.text('Shuffle'), findsOneWidget);
    expect(find.text('FOR THIS HOUR'), findsOneWidget);
    expect(find.text('For You\nNow'), findsOneWidget);
    expect(find.text('Rediscover'), findsAtLeastNWidgets(1));

    await tester.dragFrom(const Offset(200, 500), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(find.text('Top albums'), findsOneWidget);
    expect(find.byType(PageView), findsOneWidget);

    await tester.dragFrom(const Offset(200, 550), const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.dragFrom(const Offset(200, 550), const Offset(0, -450));
    await tester.pumpAndSettle();
    expect(find.text('Listening stats'), findsOneWidget);
    expect(find.text('2h 0m'), findsOneWidget);

    // Hiding shortcuts and forYou in homeRows removes them from HomePage.
    container.read(settingsProvider.notifier).update(
          (s) => s.copyWith(homeRows: [HomeRowKind.listeningStats]),
        );
    await tester.pumpAndSettle();
    expect(find.text('History'), findsNothing);
    expect(find.text('For You\nNow'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    container.dispose();
  });

  testWidgets('HomeSectionPage renders list for tracks and grid for albums/artists',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await db.upsertSongs([
      const SongDraft(
        path: '/music/a.flac',
        title: 'Get Wild',
        artist: 'TM NETWORK',
        album: 'Gift for Fanks',
        duration: Duration(minutes: 4),
      ),
      const SongDraft(
        path: '/music/b.flac',
        title: 'Abhi Abhi',
        artist: 'K.K.',
        album: 'Jism 2',
        duration: Duration(minutes: 5),
      ),
    ]);
    final songs = await db.songs();
    for (final s in songs) {
      await db.recordPlay(
        s.id,
        listened: const Duration(minutes: 5),
        completed: true,
      );
    }

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );

    container.read(settingsProvider.notifier).update(
          (s) => s.copyWith(
            homeRows: [
              HomeRowKind.topSongs,
              HomeRowKind.topAlbums,
              HomeRowKind.topArtists,
            ],
          ),
        );

    // 1. Track list view
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: HomeSectionPage(kind: HomeRowKind.topSongs),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsOneWidget);
    expect(find.text('Play all'), findsOneWidget);
    expect(find.text('Get Wild'), findsOneWidget);

    // 2. Album grid view
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: HomeSectionPage(kind: HomeRowKind.topAlbums),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('Gift for Fanks'), findsOneWidget);

    // 3. Artist grid view
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: HomeSectionPage(kind: HomeRowKind.topArtists),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GridView), findsOneWidget);
    expect(find.text('TM NETWORK'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    container.dispose();
  });
}
