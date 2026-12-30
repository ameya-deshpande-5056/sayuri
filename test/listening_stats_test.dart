import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/stats/data/listening_stats.dart';

void main() {
  final now = DateTime(2026, 12, 30, 18, 0);

  const songs = [
    Song(
      id: 1,
      path: '/music/a.flac',
      title: 'Alpha',
      artist: 'Artist A; Artist B',
      album: 'Album One',
      artworkPath: '/cache/1.jpg',
      duration: Duration(minutes: 4),
    ),
    Song(
      id: 2,
      path: '/music/b.flac',
      title: 'Beta',
      artist: 'Artist A',
      album: 'Album Two',
      duration: Duration(minutes: 3),
    ),
  ];

  test('computes totals, rankings, heatmap, busiest day and averagePerDay', () {
    final events = [
      ListeningEvent(
        songId: 1,
        playedAt: now.subtract(const Duration(days: 1)),
        listened: const Duration(minutes: 20),
        completed: true,
      ),
      ListeningEvent(
        songId: 1,
        playedAt: now.subtract(const Duration(days: 2)),
        listened: const Duration(minutes: 10),
        completed: true,
      ),
      ListeningEvent(
        songId: 2,
        playedAt: now.subtract(const Duration(days: 2)),
        listened: const Duration(minutes: 40),
        completed: true,
      ),
      // Missing song id should still contribute to total/heatmap without crashing.
      ListeningEvent(
        songId: 999,
        playedAt: now.subtract(const Duration(days: 1)),
        listened: const Duration(minutes: 5),
        completed: false,
      ),
      // Outside the 7-day window.
      ListeningEvent(
        songId: 2,
        playedAt: now.subtract(const Duration(days: 20)),
        listened: const Duration(minutes: 100),
        completed: true,
      ),
    ];

    final stats = ListeningStats.compute(
      events,
      songs,
      range: StatsRange.week,
      now: now,
    );

    expect(stats.totalPlays, 4);
    expect(stats.totalListened, const Duration(minutes: 75));
    expect(stats.topSongs.first.label, 'Alpha');
    expect(stats.topSongs.first.value, 2);
    expect(stats.topArtists.first.label, 'Artist A');
    expect(stats.topArtists.first.value, 3);
    expect(stats.topAlbums.first.label, 'Album One');
    expect(stats.topAlbums.first.value, 2);
    // Yesterday had 25m, 2 days ago had 50m -> busiest day is 2 days ago.
    expect(stats.busiestDay?.listened, const Duration(minutes: 50));
    expect(stats.busiestDay?.minutes, 50);
    // Streak ignores empty "today" and counts yesterday + 2 days ago.
    expect(stats.streak, 2);
    expect(stats.averagePerDay, const Duration(milliseconds: 75 * 60 * 1000 ~/ 7));
    expect(stats.ringFractions, hasLength(7));
    expect(stats.ringFractions.any((r) => r.$2 == 1.0), isTrue);
  });

  test('supports all StatsRange values and empty events', () {
    for (final range in StatsRange.values) {
      final stats = ListeningStats.compute(
        const [],
        songs,
        range: range,
        now: now,
      );
      expect(stats.totalPlays, 0);
      expect(stats.totalListened, Duration.zero);
      expect(stats.streak, 0);
      expect(stats.ringFractions, isEmpty);
      expect(stats.heatmap, isNotEmpty);
    }
    expect(ListeningStats.empty.totalPlays, 0);
  });

  test('streak counts consecutive listening days ending today', () {
    final events = [
      ListeningEvent(
        songId: 1,
        playedAt: now,
        listened: const Duration(minutes: 5),
        completed: true,
      ),
      ListeningEvent(
        songId: 1,
        playedAt: now.subtract(const Duration(days: 1)),
        listened: const Duration(minutes: 5),
        completed: true,
      ),
      // Gap at day 2 stops the streak.
      ListeningEvent(
        songId: 1,
        playedAt: now.subtract(const Duration(days: 3)),
        listened: const Duration(minutes: 5),
        completed: true,
      ),
    ];

    final stats = ListeningStats.compute(
      events,
      songs,
      range: StatsRange.week,
      now: now,
    );
    expect(stats.streak, 2);
  });

  test('heatLevel maps durations into 0..4 buckets', () {
    const max = Duration(minutes: 100);
    expect(ListeningStats.heatLevel(Duration.zero, max), 0);
    expect(ListeningStats.heatLevel(const Duration(minutes: 10), Duration.zero), 0);
    expect(ListeningStats.heatLevel(const Duration(minutes: 10), max), 1);
    expect(ListeningStats.heatLevel(const Duration(minutes: 30), max), 2);
    expect(ListeningStats.heatLevel(const Duration(minutes: 55), max), 3);
    expect(ListeningStats.heatLevel(const Duration(minutes: 80), max), 4);
  });
}
