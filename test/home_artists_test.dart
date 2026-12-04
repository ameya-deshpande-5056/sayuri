import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/features/home/data/recommendations.dart';
import 'package:sayuri/features/home/presentation/home_page.dart';

Song _song({
  required int id,
  String? artist,
  int playCount = 0,
  DateTime? lastPlayed,
  String? artworkPath,
}) =>
    Song(
      id: id,
      path: '/music/$id.flac',
      title: 'Track $id',
      artist: artist,
      album: 'Album',
      duration: const Duration(minutes: 3),
      playCount: playCount,
      lastPlayed: lastPlayed,
      artworkPath: artworkPath,
      dateAdded: DateTime(2026, 1, 1),
    );

void main() {
  final now = DateTime(2026, 6, 1);

  RecommendationEngine engine(
    List<Song> songs, {
    List<ListeningEvent> events = const [],
  }) =>
      RecommendationEngine(songs: songs, events: events, now: now);

  final library = [
    _song(
      id: 1,
      artist: 'Aurora',
      playCount: 4,
      lastPlayed: now.subtract(const Duration(days: 10)),
      artworkPath: '/art/aurora.jpg',
    ),
    // A featured credit counts towards both artists, like the Artists tab.
    _song(
      id: 2,
      artist: 'Aurora; Björk',
      playCount: 2,
      lastPlayed: now.subtract(const Duration(days: 5)),
    ),
    _song(id: 3, artist: 'Björk'),
    _song(id: 4, artist: null, playCount: 1),
  ];

  group('artist aggregation (G21)', () {
    test('builds a catalog with per-artist song and play counts', () {
      final catalog = engine(library).artistCatalog;
      final byName = {for (final artist in catalog) artist.name: artist};

      expect(byName.keys, containsAll(['Aurora', 'Björk', 'Unknown artist']));
      expect(byName['Aurora']!.songCount, 2);
      expect(byName['Aurora']!.playCount, 6);
      expect(byName['Aurora']!.artworkPath, '/art/aurora.jpg');
      // Björk owns one song and is credited on the duet.
      expect(byName['Björk']!.songCount, 2);
      expect(byName['Björk']!.playCount, 2);
      // A song without an artist still belongs to the unknown artist.
      expect(byName['Unknown artist']!.songCount, 1);
    });

    test('artists lists the library alphabetically', () {
      expect(
        engine(library).artists.map((a) => a.name),
        ['Aurora', 'Björk', 'Unknown artist'],
      );
    });

    test('top artists rank by summed play count', () {
      final top = engine(library).topArtists;
      expect(top.map((a) => a.name), ['Aurora', 'Björk', 'Unknown artist']);
      expect(top.first.playCount, 6);
    });

    test('on-repeat artists need more than one play', () {
      final repeats = engine(library).onRepeatArtists;
      expect(repeats.map((a) => a.name), ['Aurora', 'Björk']);
    });

    test('trending artists follow recent events and fall back to top artists',
        () {
      final recent = engine(
        library,
        events: [
          ListeningEvent(
            songId: 3,
            playedAt: now.subtract(const Duration(days: 2)),
            listened: const Duration(minutes: 3),
            completed: true,
          ),
          ListeningEvent(
            songId: 4,
            playedAt: now.subtract(const Duration(days: 20)),
            listened: const Duration(minutes: 3),
            completed: true,
          ),
        ],
      );
      expect(recent.trendingArtists.first.name, 'Björk');

      // No events in the window: the row still shows real artists.
      expect(
        engine(library).trendingArtists.map((a) => a.name),
        ['Aurora', 'Björk', 'Unknown artist'],
      );
    });

    test('forgotten artists are the most neglected first', () {
      final forgotten = engine([
        ...library,
        _song(
          id: 5,
          artist: 'Choir',
          playCount: 1,
          lastPlayed: now.subtract(const Duration(days: 90)),
        ),
      ]).forgottenArtists;
      final names = forgotten.map((a) => a.name).toList();
      // Never played first, then the longest-neglected artist.
      expect(names, ['Unknown artist', 'Choir']);
      expect(names, isNot(contains('Aurora')));
      expect(names, isNot(contains('Björk')));
    });

    test('artist rows are generated instead of being skipped', () {
      final rows = engine(library).buildRows([
        HomeRowKind.artists,
        HomeRowKind.topArtists,
        HomeRowKind.onRepeatArtists,
        HomeRowKind.trendingArtists,
        HomeRowKind.forgottenArtists,
      ]);

      expect(rows.map((r) => r.kind), [
        HomeRowKind.artists,
        HomeRowKind.topArtists,
        HomeRowKind.onRepeatArtists,
        HomeRowKind.trendingArtists,
        HomeRowKind.forgottenArtists,
      ]);
      for (final row in rows) {
        expect(row.artists, isNotEmpty);
        expect(row.songs, isEmpty);
      }
      expect(rows.first.artists.map((a) => a.name),
          ['Aurora', 'Björk', 'Unknown artist']);
    });

    test('artist rows never show songs under an artist title', () {
      final rows = engine(library).buildRows([
        HomeRowKind.topArtists,
        HomeRowKind.onRepeatArtists,
        HomeRowKind.trendingArtists,
      ]);
      expect(rows.expand((r) => r.songs), isEmpty);
      expect(rows.expand((r) => r.artists), isNotEmpty);
    });

    test('an empty library produces no artist rows', () {
      final rows = engine(const []).buildRows([
        HomeRowKind.artists,
        HomeRowKind.topArtists,
        HomeRowKind.forgottenArtists,
      ]);
      expect(rows, isEmpty);
    });
  });

  group('HomeArtistSection', () {
    testWidgets('renders artist names, subtitles and taps', (tester) async {
      HomeArtist? tapped;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(useMaterial3: true),
          home: Scaffold(
            body: HomeArtistSection(
              title: 'Top artists',
              artists: const [
                HomeArtist(name: 'Aurora', songCount: 3, playCount: 12),
                HomeArtist(name: 'Björk', songCount: 1, playCount: 2),
              ],
              onTapArtist: (artist) => tapped = artist,
            ),
          ),
        ),
      );

      expect(find.text('Top artists'), findsOneWidget);
      expect(find.text('2 artists'), findsOneWidget);
      expect(find.text('Aurora'), findsOneWidget);
      expect(find.text('3 songs'), findsOneWidget);
      expect(find.text('1 song'), findsOneWidget);

      await tester.tap(find.text('Aurora'));
      await tester.pump();
      expect(tapped?.name, 'Aurora');
    });

    testWidgets('draws nothing when there are no artists', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HomeArtistSection(
              title: 'Artists',
              artists: const [],
              onTapArtist: (_) {},
            ),
          ),
        ),
      );
      expect(find.text('Artists'), findsNothing);
    });
  });
}
