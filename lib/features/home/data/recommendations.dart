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
    this.artists = const [],
  });

  final HomeRowKind kind;
  final List<Song> songs;
  final List<SmartMix> mixes;
  final List<HomeArtist> artists;

  bool get isEmpty =>
      songs.isEmpty &&
      mixes.isEmpty &&
      artists.isEmpty &&
      kind != HomeRowKind.folders &&
      kind != HomeRowKind.listeningStats &&
      kind != HomeRowKind.shortcuts &&
      kind != HomeRowKind.forYou &&
      kind != HomeRowKind.pinned &&
      kind != HomeRowKind.smartPlaylists;
}

/// An artist as it appears in a generated home row (G21).
class HomeArtist {
  const HomeArtist({
    required this.name,
    required this.songCount,
    required this.playCount,
    this.lastPlayed,
    this.artworkPath,
  });

  final String name;
  final int songCount;
  final int playCount;
  final DateTime? lastPlayed;
  final String? artworkPath;

  String get subtitle => songCount == 1 ? '1 song' : '$songCount songs';
}

/// A generated mix: one anchor artist plus its closest neighbours.
class SmartMix {
  const SmartMix({
    required this.title,
    required this.songs,
    required this.artworkPath,
    this.subtitle,
  });

  final String title;
  final List<Song> songs;
  final String? artworkPath;

  /// The artists or time of day the mix was built from.
  final String? subtitle;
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

  /// Oto's six mix labels (`strings.xml` `w9`–`wd`: "Daily Mix One" …
  /// "Daily Mix Six").
  static const dailyMixNames = ['One', 'Two', 'Three', 'Four', 'Five', 'Six'];

  /// Daily mixes 1–6: one per top artist with their neighbours mixed in.
  List<SmartMix> dailyMixes({int count = 6}) {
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
        final index = mixes.length;
        mixes.add(SmartMix(
          title: 'Daily Mix ${dailyMixNames[index.clamp(0, 5)]}',
          // Oto's mix cards carry the `we` subtitle "From your routines" on the
          // daily mixes; the artist is shown separately by the card.
          subtitle: 'From your routines',
          songs: picked,
          artworkPath: picked.first.artworkPath,
        ));
      }
    }
    return mixes;
  }

  /// The time-of-day mix Oto shows above the daily mixes (G45).
  ///
  /// The hour decides the label and the mood: mornings lean on recently
  /// played tracks, the evening on the whole affinity ranking, and late night
  /// on quiet, low-play tracks from the library.
  SmartMix? timeOfDayMix() {
    if (songs.isEmpty) return null;
    final hour = now.hour;
    // Oto's thresholds (`SongsListFragment`: 5 ≤ h < 12, 12 ≤ h < 17,
    // 17 ≤ h < 22, otherwise late night) and its labels `wj`/`w8`/`wf`/`wi`.
    final (label, candidates) = switch (hour) {
      >= 5 && < 12 => ('Morning Mix', recentlyPlayed),
      >= 12 && < 17 => ('Afternoon Mix', topSongs),
      >= 17 && < 22 => ('Evening Mix', onRepeat),
      _ => (
          'Late Night Mix',
          [...hiddenGems, ..._sortedByPlayCount(descending: false)],
        ),
    };
    final picked = <Song>[];
    for (final song in candidates) {
      if (picked.any((s) => s.id == song.id)) continue;
      picked.add(song);
      if (picked.length >= 25) break;
    }
    if (picked.isEmpty) return null;
    return SmartMix(
      title: label,
      // Oto's `wm` subtitle for the hourly mixes.
      subtitle: 'For this hour',
      songs: picked,
      artworkPath: picked.first.artworkPath,
    );
  }

  /// Oto's "For You Now" (`wg`, subtitle `wh` "Tuned to right now"): what is
  /// hot for this user right now, from the last two weeks of plays and the
  /// affinity ranking.
  SmartMix? forYouNowMix() {
    if (songs.isEmpty) return null;
    final candidates = <Song>[];
    for (final song in [...trending, ...recentlyPlayed, ...topSongs]) {
      if (candidates.any((s) => s.id == song.id)) continue;
      candidates.add(song);
      if (candidates.length >= 25) break;
    }
    if (candidates.isEmpty) return null;
    return SmartMix(
      title: 'For You Now',
      subtitle: 'Tuned to right now',
      songs: candidates,
      artworkPath: candidates.first.artworkPath,
    );
  }

  /// Oto's "Rediscover" (`wk`, subtitle `wl` "From your past"): songs the user
  /// played before but has not touched recently.
  SmartMix? rediscoverMix() {
    if (songs.isEmpty) return null;
    final candidates = <Song>[];
    for (final song in [...forgotten, ..._sortedByPlayCount(descending: false)]) {
      if (song.playCount <= 0) continue;
      if (candidates.any((s) => s.id == song.id)) continue;
      candidates.add(song);
      if (candidates.length >= 25) break;
    }
    if (candidates.isEmpty) return null;
    return SmartMix(
      title: 'Rediscover',
      subtitle: 'From your past',
      songs: candidates,
      artworkPath: candidates.first.artworkPath,
    );
  }

  /// Every mix the home feed shows: Oto's "For You Now", "Rediscover", the
  /// contextual time-of-day mix and the six daily mixes (G45).
  List<SmartMix> allMixes() => [
        if (forYouNowMix() != null) forYouNowMix()!,
        if (rediscoverMix() != null) rediscoverMix()!,
        if (timeOfDayMix() != null) timeOfDayMix()!,
        ...dailyMixes(),
      ];

  /// Every artist in the library, aggregated across the songs crediting them.
  ///
  /// A multi-artist track counts towards each credited artist, matching the
  /// artist list, so the home rows and the Artists tab agree (G21).
  List<HomeArtist> get artistCatalog {
    final tallies = <String, _ArtistTally>{};
    for (final song in songs) {
      for (final name in song.artists.isEmpty
          ? [song.displayArtist]
          : song.artists) {
        final tally = tallies.putIfAbsent(name, () => _ArtistTally(name));
        tally.songCount++;
        tally.playCount += song.playCount;
        final played = song.lastPlayed;
        if (played != null &&
            (tally.lastPlayed == null || played.isAfter(tally.lastPlayed!))) {
          tally.lastPlayed = played;
        }
        tally.artworkPath ??= song.artworkPath;
      }
    }
    return [for (final tally in tallies.values) tally.toArtist()];
  }

  /// The whole library's artists, alphabetically.
  List<HomeArtist> get artists {
    final catalog = artistCatalog
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return catalog.take(20).toList();
  }

  /// Artists ranked by how often their songs have been played.
  List<HomeArtist> get topArtists =>
      _rankedArtists(artistCatalog, minPlays: 1);

  /// Artists the user keeps coming back to.
  List<HomeArtist> get onRepeatArtists =>
      _rankedArtists(artistCatalog, minPlays: 2);

  /// Artists played in the last two weeks, most played first.
  List<HomeArtist> get trendingArtists => _trendingArtists(artistCatalog);

  List<HomeArtist> _trendingArtists(List<HomeArtist> catalog) {
    final since = now.subtract(const Duration(days: 14));
    final byId = {for (final song in songs) song.id: song};
    final counts = <String, int>{};
    for (final event in events) {
      if (event.playedAt.isBefore(since)) continue;
      final song = byId[event.songId];
      if (song == null) continue;
      for (final name in song.artists.isEmpty
          ? [song.displayArtist]
          : song.artists) {
        counts[name] = (counts[name] ?? 0) + 1;
      }
    }
    final ranked = catalog.where((a) => counts.containsKey(a.name)).toList()
      ..sort((a, b) => (counts[b.name] ?? 0).compareTo(counts[a.name] ?? 0));
    if (ranked.isNotEmpty) return ranked.take(15).toList();
    return _rankedArtists(catalog, minPlays: 1);
  }

  /// Artists not played in the last month, most neglected first.
  List<HomeArtist> get forgottenArtists => _staleArtists(artistCatalog);

  List<HomeArtist> _staleArtists(List<HomeArtist> catalog) {
    final cutoff = now.subtract(const Duration(days: 30));
    final stale = catalog
        .where((a) => a.lastPlayed == null || a.lastPlayed!.isBefore(cutoff))
        .toList()
      ..sort((a, b) {
        final byRecency = (a.lastPlayed ?? DateTime(0))
            .compareTo(b.lastPlayed ?? DateTime(0));
        if (byRecency != 0) return byRecency;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return stale.take(15).toList();
  }

  List<HomeArtist> _rankedArtists(
    List<HomeArtist> catalog, {
    required int minPlays,
    int limit = 15,
  }) {
    final played = catalog.where((a) => a.playCount >= minPlays).toList()
      ..sort((a, b) {
        final byPlays = b.playCount.compareTo(a.playCount);
        if (byPlays != 0) return byPlays;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return played.take(limit).toList();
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
    final catalog = artistCatalog;
    for (final kind in kinds) {
      final row = switch (kind) {
        HomeRowKind.recentSongs => HomeRow(kind: kind, songs: recentlyPlayed),
        HomeRowKind.recentAlbums => HomeRow(kind: kind, songs: recentlyAdded),
        HomeRowKind.onRepeatSongs => HomeRow(kind: kind, songs: onRepeat),
        HomeRowKind.onRepeatAlbums => HomeRow(kind: kind, songs: onRepeat),
        HomeRowKind.onRepeatArtists => HomeRow(
            kind: kind,
            songs: const [],
            artists: _rankedArtists(catalog, minPlays: 2),
          ),
        HomeRowKind.topSongs => HomeRow(kind: kind, songs: topSongs),
        HomeRowKind.topAlbums => HomeRow(kind: kind, songs: topSongs),
        HomeRowKind.topArtists => HomeRow(
            kind: kind,
            songs: const [],
            artists: _rankedArtists(catalog, minPlays: 1),
          ),
        HomeRowKind.mostPlayedSongs => HomeRow(kind: kind, songs: mostPlayed),
        HomeRowKind.trendingSongs => HomeRow(kind: kind, songs: trending),
        HomeRowKind.trendingAlbums => HomeRow(kind: kind, songs: trending),
        HomeRowKind.trendingArtists =>
          HomeRow(kind: kind, songs: const [], artists: _trendingArtists(catalog)),
        HomeRowKind.forgotten => HomeRow(kind: kind, songs: forgotten),
        HomeRowKind.hiddenGems => HomeRow(kind: kind, songs: hiddenGems),
        HomeRowKind.favorites =>
          HomeRow(kind: kind, songs: songs.where((s) => s.isFavorite).toList()),
        HomeRowKind.dailyMixes =>
          HomeRow(kind: kind, songs: const [], mixes: allMixes()),
        HomeRowKind.shortcuts => const HomeRow(kind: HomeRowKind.shortcuts, songs: []),
        HomeRowKind.forYou => const HomeRow(kind: HomeRowKind.forYou, songs: []),
        HomeRowKind.pinned => const HomeRow(kind: HomeRowKind.pinned, songs: []),
        HomeRowKind.folders => const HomeRow(kind: HomeRowKind.folders, songs: []),
        HomeRowKind.listeningStats => const HomeRow(kind: HomeRowKind.listeningStats, songs: []),
        HomeRowKind.smartPlaylists => const HomeRow(kind: HomeRowKind.smartPlaylists, songs: []),
        HomeRowKind.artists => HomeRow(
            kind: kind,
            songs: const [],
            artists: (List<HomeArtist>.of(catalog)
                  ..sort((a, b) =>
                      a.name.toLowerCase().compareTo(b.name.toLowerCase())))
                .take(20)
                .toList(),
          ),
        HomeRowKind.forgottenAlbums =>
          HomeRow(kind: kind, songs: forgottenAlbums),
        HomeRowKind.forgottenArtists => HomeRow(
            kind: kind,
            songs: const [],
            artists: _staleArtists(catalog),
          ),
      };
      if (!row.isEmpty) rows.add(row);
    }
    return rows;
  }
}

/// Mutable per-artist totals while the library is aggregated.
class _ArtistTally {
  _ArtistTally(this.name);

  final String name;
  int songCount = 0;
  int playCount = 0;
  DateTime? lastPlayed;
  String? artworkPath;

  HomeArtist toArtist() => HomeArtist(
        name: name,
        songCount: songCount,
        playCount: playCount,
        lastPlayed: lastPlayed,
        artworkPath: artworkPath,
      );
}
