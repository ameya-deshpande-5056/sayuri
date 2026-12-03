import 'dart:math' as math;

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';

/// Supported time ranges for the stats screen.
enum StatsRange {
  day('Day', Duration(days: 1)),
  week('Week', Duration(days: 7)),
  month('Month', Duration(days: 30)),
  year('Year', Duration(days: 365)),
  allTime('All time', null);

  const StatsRange(this.label, this.window);
  final String label;
  final Duration? window;

  Duration sinceDuration(DateTime now) => window ?? const Duration(days: 3650);
}

/// One ranked entry in a stats list.
class StatEntry {
  const StatEntry({required this.label, required this.value, this.subtitle, this.artworkPath});

  final String label;
  final int value;
  final String? subtitle;
  final String? artworkPath;
}

/// One cell of the activity heatmap.
class HeatmapDay {
  const HeatmapDay({required this.date, required this.listened});

  final DateTime date;
  final Duration listened;

  int get minutes => listened.inMinutes;
}

/// Aggregated listening statistics for a range.
class ListeningStats {
  const ListeningStats({
    required this.range,
    required this.totalListened,
    required this.totalPlays,
    required this.topSongs,
    required this.topAlbums,
    required this.topArtists,
    required this.heatmap,
    required this.busiestDay,
    required this.averagePerDay,
    required this.streak,
  });

  final StatsRange range;
  final Duration totalListened;
  final int totalPlays;
  final List<StatEntry> topSongs;
  final List<StatEntry> topAlbums;
  final List<StatEntry> topArtists;
  final List<HeatmapDay> heatmap;
  final HeatmapDay? busiestDay;
  final Duration averagePerDay;
  final int streak;

  static const empty = ListeningStats(
    range: StatsRange.week,
    totalListened: Duration.zero,
    totalPlays: 0,
    topSongs: [],
    topAlbums: [],
    topArtists: [],
    heatmap: [],
    busiestDay: null,
    averagePerDay: Duration.zero,
    streak: 0,
  );

  /// Aggregates [events] for [range], using [songs] for labels/grouping.
  static ListeningStats compute(
    List<ListeningEvent> events,
    List<Song> songs, {
    required StatsRange range,
    DateTime? now,
  }) {
    final reference = now ?? DateTime.now();
    final since = reference.subtract(range.sinceDuration(reference));
    final relevant = events.where((e) => !e.playedAt.isBefore(since)).toList();
    final byId = {for (final song in songs) song.id: song};

    var total = Duration.zero;
    final perDay = <DateTime, Duration>{};
    final perSong = <int, int>{};
    final perArtist = <String, int>{};
    final perAlbum = <String, int>{};
    String? albumArtwork;

    for (final event in relevant) {
      total += event.listened;
      final day = DateTime(event.playedAt.year, event.playedAt.month, event.playedAt.day);
      perDay[day] = (perDay[day] ?? Duration.zero) + event.listened;
      perSong[event.songId] = (perSong[event.songId] ?? 0) + 1;
      final song = byId[event.songId];
      if (song == null) continue;
      for (final artist in song.artists) {
        perArtist[artist] = (perArtist[artist] ?? 0) + 1;
      }
      final albumKey = '${song.displayAlbum}\u0000${song.libraryArtist}';
      perAlbum[albumKey] = (perAlbum[albumKey] ?? 0) + 1;
      albumArtwork ??= song.artworkPath;
    }

    final days = _fillDays(perDay, since: since, now: reference);
    final busiest = days.isEmpty
        ? null
        : days.reduce((a, b) => a.listened >= b.listened ? a : b);
    final spanDays = math.max(
      1,
      reference.difference(since).inDays,
    );

    List<StatEntry> rank(Map<String, int> map, {int limit = 10}) {
      final entries = map.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      return [
        for (final entry in entries.take(limit))
          StatEntry(label: entry.key.split('\u0000').first, value: entry.value),
      ];
    }

    final songEntries = perSong.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ListeningStats(
      range: range,
      totalListened: total,
      totalPlays: relevant.length,
      topSongs: [
        for (final entry in songEntries.take(10))
          if (byId[entry.key] != null)
            StatEntry(
              label: byId[entry.key]!.title,
              value: entry.value,
              subtitle: byId[entry.key]!.displayArtist,
              artworkPath: byId[entry.key]!.artworkPath,
            ),
      ],
      topAlbums: rank(perAlbum),
      topArtists: rank(perArtist),
      heatmap: days,
      busiestDay: busiest,
      averagePerDay: Duration(
        milliseconds: total.inMilliseconds ~/ spanDays,
      ),
      streak: _streak(days, now: reference),
    );
  }

  static List<HeatmapDay> _fillDays(
    Map<DateTime, Duration> perDay, {
    required DateTime since,
    required DateTime now,
  }) {
    final days = <HeatmapDay>[];
    var cursor = DateTime(now.year, now.month, now.day);
    final start = DateTime(since.year, since.month, since.day);
    final limit = 371; // a little over a year
    var count = 0;
    while (!cursor.isBefore(start) && count < limit) {
      days.add(HeatmapDay(date: cursor, listened: perDay[cursor] ?? Duration.zero));
      cursor = cursor.subtract(const Duration(days: 1));
      count++;
    }
    return days.reversed.toList();
  }

  static int _streak(List<HeatmapDay> days, {required DateTime now}) {
    var streak = 0;
    for (var i = days.length - 1; i >= 0; i--) {
      final day = days[i];
      final isToday = day.date.year == now.year &&
          day.date.month == now.month &&
          day.date.day == now.day;
      if (day.listened == Duration.zero) {
        if (isToday) continue;
        break;
      }
      streak++;
    }
    return streak;
  }

  /// Buckets for the stat rings: (label, fraction of the busiest day).
  List<(String, double)> get ringFractions {
    final max = busiestDay?.listened.inMinutes ?? 0;
    if (max == 0) return const [];
    return [
      for (final day in heatmap.sublist(math.max(0, heatmap.length - 7)))
        (day.date.weekday.toString(), day.listened.inMinutes / max),
    ];
  }

  /// Heatmap intensity in 5 levels, matching GitHub-style calendars.
  static int heatLevel(Duration listened, Duration busiest) {
    if (listened == Duration.zero || busiest == Duration.zero) return 0;
    final ratio = listened.inSeconds / busiest.inSeconds;
    if (ratio >= 0.75) return 4;
    if (ratio >= 0.5) return 3;
    if (ratio >= 0.25) return 2;
    return 1;
  }
}
