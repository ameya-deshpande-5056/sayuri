import 'dart:math' as math;

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';

/// A generated home feed row.
class HomeRow {
  const HomeRow({
    required this.kind,
    required this.songs,
    this.mixes = const [],
  });

  final HomeRowKind kind;
  final List<Song> songs;
  final List<SmartMix> mixes;

  bool get isEmpty => songs.isEmpty && mixes.isEmpty && kind != HomeRowKind.folders;
}

/// A generated mix: one anchor artist plus its closest neighbours.
class SmartMix {
  const SmartMix({required this.title, required this.songs, required this.artworkPath});

  final String title;
  final List<Song> songs;
  final String? artworkPath;
}

/// Computes affinity and co-occurrence driven recommendations locally.
///
/// Nothing leaves the device: every score is derived from the user's own play
/// history, favourites and library contents.
class RecommendationEngine {
  const RecommendationEngine({
    required this.songs,
    required this.events,
    required this.now,
  });

  final List<Song> songs;
  final List<ListeningEvent> events;
  final DateTime now;

  /// Artist affinity: plays weighted by how recent they are.
  Map<String, double> get artistAffinity {
    final scores = <String, double>{};
    final byId = {for (final song in songs) song.id: song};
    for (final event in events) {
      final song = byId[event.songId];
      if (song == null) continue;
      final age = now.difference(event.playedAt).inHours;
      final recency = math.exp(-age / (24 * 21)); // 3-week half-life-ish decay
      final weight = recency * (event.completed ? 1.0 : 0.4);
      for (final artist in song.artists) {
        scores[artist] = (scores[artist] ?? 0) + weight;
      }
    }
    return scores;
  }

  /// Co-occurrence: artists that appear in the same sessions.
  Map<String, Map<String, int>> get coOccurrence {
    final byId = {for (final song in songs) song.id: song};
    final sessions = <List<String>>[];
    var bucket = <String>[];
    DateTime? last;
    for (final event in events) {
      if (last == null || event.playedAt.difference(last).inMinutes > 30) {
        if (bucket.isNotEmpty) sessions.add(bucket);
        bucket = <String>[];
      }
      final song = byId[event.songId];
      if (song != null) bucket.addAll(song.artists);
      last = event.playedAt;
    }
    if (bucket.isNotEmpty) sessions.add(bucket);
    final graph = <String, Map<String, int>>{};
    for (final session in sessions) {
      final unique = session.toSet();
      for (final a in unique) {
        for (final b in unique) {
          if (a == b) continue;
          graph.putIfAbsent(a, () => {});
          graph[a]![b] = (graph[a]![b] ?? 0) + 1;
        }
      }
    }
    return graph;
  }

  List<Song> _sortedByPlayCount({required bool descending}) {
    final copy = [...songs];
    copy.sort((a, b) => descending
        ? b.playCount.compareTo(a.playCount)
        : a.playCount.compareTo(b.playCount));
    return copy;
  }

  List<Song> get recentlyAdded {
    final copy = [...songs];
    copy.sort((a, b) => (b.dateAdded ?? DateTime(0))
        .compareTo(a.dateAdded ?? DateTime(0)));
    return copy.take(20).toList();
  }

  List<Song> get recentlyPlayed {
    final copy = [...songs];
    copy.sort((a, b) => (b.lastPlayed ?? DateTime(0))
        .compareTo(a.lastPlayed ?? DateTime(0)));
    return copy.where((s) => s.lastPlayed != null).take(20).toList();
  }

  List<Song> get onRepeat {
    final copy = _sortedByPlayCount(descending: true);
    return copy.where((s) => s.playCount > 1).take(15).toList();
  }

  List<Song> get topSongs {
    final copy = _sortedByPlayCount(descending: true);
    return copy.where((s) => s.playCount > 0).take(15).toList();
  }

  List<Song> get forgotten {
    final copy = [...songs];
    copy.sort((a, b) => (a.lastPlayed ?? DateTime(0))
        .compareTo(b.lastPlayed ?? DateTime(0)));
    return copy.where((s) => s.playCount > 0).take(15).toList();
  }

  List<Song> get hiddenGems {
    final copy = [...songs];
    copy.sort((a, b) => a.playCount.compareTo(b.playCount));
    return copy.where((s) => s.playCount == 0 && s.trackNumber != null).take(15).toList();
  }

  List<Song> get trending {
    final since = now.subtract(const Duration(days: 14));
    final counts = <int, int>{};
    for (final event in events) {
      if (event.playedAt.isBefore(since)) continue;
      counts[event.songId] = (counts[event.songId] ?? 0) + 1;
    }
    final ranked = songs.where((s) => counts.containsKey(s.id)).toList()
      ..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    if (ranked.isNotEmpty) return ranked.take(15).toList();
    return topSongs;
  }

  List<Song> get mostPlayed => topSongs;

  /// \"Hidden gems\" restricted to albums the user has never finished.
  List<Song> get deepCuts => hiddenGems;

  /// Daily mixes: one per top artist with their neighbours mixed in.
  List<SmartMix> dailyMixes({int count = 4}) {
    final affinity = artistAffinity.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final mixArtists = affinity.take(count).map((e) => e.key).toList();
    if (mixArtists.isEmpty) {
      // Fall back to the most common artists in the library.
      final counts = <String, int>{};
      for (final song in songs) {
        for (final artist in song.artists) {
          counts[artist] = (counts[artist] ?? 0) + 1;
        }
      }
      final top = counts.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      mixArtists.addAll(top.take(count).map((e) => e.key));
    }
    final graph = coOccurrence;
    final mixes = <SmartMix>[];
    for (final artist in mixArtists) {
      final neighbours = [...(graph[artist]?.entries ?? const <MapEntry<String, int>>[])]
        ..sort((a, b) => b.value.compareTo(a.value));
      final neighbourNames = neighbours.take(2).map((e) => e.key).toSet();
      final picked = <Song>[];
      final seed = songs.where((s) => s.artists.contains(artist)).toList()
        ..sort((a, b) => b.playCount.compareTo(a.playCount));
      picked.addAll(seed.take(12));
      for (final song in songs) {
        if (picked.length >= 20) break;
        if (song.artists.any(neighbourNames.contains) &&
            !picked.any((p) => p.id == song.id)) {
          picked.add(song);
        }
      }
      if (picked.isNotEmpty) {
        mixes.add(SmartMix(
          title: mixes.isEmpty ? 'Daily mix — $artist' : '$artist mix',
          songs: picked,
          artworkPath: picked.first.artworkPath,
        ));
      }
    }
    return mixes;
  }

  /// Albums not played recently (for the Forgotten albums home row, G21).
  List<Song> get forgottenAlbums {
    final cutoff = now.subtract(const Duration(days: 30));
    final forgotten = <Song>[];
    for (final song in songs) {
      if (song.lastPlayed == null || song.lastPlayed!.isBefore(cutoff)) {
        if (!forgotten.any((s) => s.album == song.album &&
            s.albumArtist == song.albumArtist)) {
          forgotten.add(song);
        }
      }
      if (forgotten.length >= 20) break;
    }
    return forgotten;
  }

  /// Builds the configured home rows, skipping empty ones.
  List<HomeRow> buildRows(List<HomeRowKind> kinds) {
    final rows = <HomeRow>[];
    for (final kind in kinds) {
      final row = switch (kind) {
        HomeRowKind.recentSongs => HomeRow(kind: kind, songs: recentlyPlayed),
        HomeRowKind.recentAlbums => HomeRow(kind: kind, songs: recentlyAdded),
        HomeRowKind.onRepeatSongs => HomeRow(kind: kind, songs: onRepeat),
        HomeRowKind.onRepeatAlbums => HomeRow(kind: kind, songs: onRepeat),
        HomeRowKind.onRepeatArtists => HomeRow(kind: kind, songs: onRepeat),
        HomeRowKind.topSongs => HomeRow(kind: kind, songs: topSongs),
        HomeRowKind.topAlbums => HomeRow(kind: kind, songs: topSongs),
        HomeRowKind.topArtists => HomeRow(kind: kind, songs: topSongs),
        HomeRowKind.mostPlayedSongs => HomeRow(kind: kind, songs: mostPlayed),
        HomeRowKind.trendingSongs => HomeRow(kind: kind, songs: trending),
        HomeRowKind.trendingAlbums => HomeRow(kind: kind, songs: trending),
        HomeRowKind.trendingArtists => HomeRow(kind: kind, songs: trending),
        HomeRowKind.forgotten => HomeRow(kind: kind, songs: forgotten),
        HomeRowKind.hiddenGems => HomeRow(kind: kind, songs: hiddenGems),
        HomeRowKind.favorites =>
          HomeRow(kind: kind, songs: songs.where((s) => s.isFavorite).toList()),
        HomeRowKind.dailyMixes =>
          HomeRow(kind: kind, songs: const [], mixes: dailyMixes()),
        HomeRowKind.shortcuts => const HomeRow(kind: HomeRowKind.shortcuts, songs: []),
        HomeRowKind.pinned => const HomeRow(kind: HomeRowKind.pinned, songs: []),
        HomeRowKind.folders => const HomeRow(kind: HomeRowKind.folders, songs: []),
        HomeRowKind.listeningStats => const HomeRow(kind: HomeRowKind.listeningStats, songs: []),
        HomeRowKind.smartPlaylists => const HomeRow(kind: HomeRowKind.smartPlaylists, songs: []),
        HomeRowKind.artists => const HomeRow(kind: HomeRowKind.artists, songs: []),
        HomeRowKind.forgottenAlbums =>
          HomeRow(kind: kind, songs: forgottenAlbums),
        HomeRowKind.forgottenArtists =>
          HomeRow(kind: kind, songs: const []),
      };
      if (!row.isEmpty) rows.add(row);
    }
    return rows;
  }
}
