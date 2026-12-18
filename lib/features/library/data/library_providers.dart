import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/settings/sort_options.dart';
import '../../player/data/player_controller.dart';
import 'library_filters.dart';
import 'media_scanner.dart';
import 'song_deletion.dart';
import 'startup_scan.dart';

// The sort enums live in core settings because the chosen order is persisted
// with AppSettings; re-exported so screens keep importing just this file.
export '../../../core/settings/sort_options.dart';

/// Bumped whenever the library changes so dependent providers reload.
final libraryRevisionProvider = StateProvider<int>((ref) => 0);

/// List orders are read from the persisted settings (G8); [sortActionsProvider]
/// is the only writer.
final songsSortProvider = Provider<SongsSort>(
  (ref) => ref.watch(settingsProvider).songsSort,
);
final albumSortProvider = Provider<CollectionSort>(
  (ref) => ref.watch(settingsProvider).albumSort,
);
final artistSortProvider = Provider<CollectionSort>(
  (ref) => ref.watch(settingsProvider).artistSort,
);
final genreSortProvider = Provider<CollectionSort>(
  (ref) => ref.watch(settingsProvider).genreSort,
);
final folderSortProvider = Provider<CollectionSort>(
  (ref) => ref.watch(settingsProvider).folderSort,
);
final playlistSortProvider = Provider<PlaylistSort>(
  (ref) => ref.watch(settingsProvider).playlistSort,
);

/// Persists list order changes.
///
/// The sort menus go through these methods instead of writing provider state,
/// so a choice can never be displayed while silently forgotten at restart.
class SortActions {
  SortActions(this._ref);

  final Ref _ref;

  void _update(AppSettings Function(AppSettings) transform) =>
      _ref.read(settingsProvider.notifier).update(transform);

  void songs(SongsSort value) =>
      _update((s) => s.copyWith(songsSort: value));

  void albums(CollectionSort value) =>
      _update((s) => s.copyWith(albumSort: value));

  void artists(CollectionSort value) =>
      _update((s) => s.copyWith(artistSort: value));

  void genres(CollectionSort value) =>
      _update((s) => s.copyWith(genreSort: value));

  void folders(CollectionSort value) =>
      _update((s) => s.copyWith(folderSort: value));

  void playlists(PlaylistSort value) =>
      _update((s) => s.copyWith(playlistSort: value));
}

final sortActionsProvider = Provider<SortActions>((ref) => SortActions(ref));

/// Orders folders by the saved folder sort.
List<LibraryFolder> sortFolders(
  List<LibraryFolder> folders,
  CollectionSort sort,
) {
  final sorted = List<LibraryFolder>.of(folders);
  sorted.sort((a, b) => switch (sort) {
        CollectionSort.name =>
          a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        CollectionSort.songCount => b.songCount.compareTo(a.songCount),
      });
  return sorted;
}

/// Orders playlists with pinned ones first, then by the saved playlist sort.
List<Playlist> sortPlaylists(List<Playlist> playlists, PlaylistSort sort) {
  final sorted = List<Playlist>.of(playlists);
  sorted.sort((a, b) {
    if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
    return switch (sort) {
      PlaylistSort.name =>
        a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      PlaylistSort.songCount => b.songCount.compareTo(a.songCount),
      PlaylistSort.recentlyUpdated => (b.updatedAt ?? DateTime(0))
          .compareTo(a.updatedAt ?? DateTime(0)),
    };
  });
  return sorted;
}

/// The duration filter chosen in Settings → Library (G35).
final durationFilterProvider = Provider<DurationFilter>(
  (ref) => DurationFilter.fromSettings(ref.watch(settingsProvider)),
);

/// Custom album/artist/playlist covers (G37).
final artworkOverridesProvider = FutureProvider<Map<String, String>>((ref) {
  ref.watch(libraryRevisionProvider);
  return ref.watch(databaseProvider).artworkOverrides();
});

final allSongsProvider = FutureProvider<List<Song>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final sort = ref.watch(songsSortProvider);
  final songs = await ref.watch(databaseProvider).songs(orderBy: sort.orderBy);
  return ref.watch(durationFilterProvider).apply(songs);
});

final allAlbumsProvider = FutureProvider<List<Album>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final sort = ref.watch(albumSortProvider);
  final settings = ref.watch(settingsProvider);
  var albums = await ref.watch(databaseProvider).albums();
  albums = filterSingles(albums, includeSingles: settings.includeSingles);
  albums = applyAlbumArtwork(
    albums,
    ref.watch(artworkOverridesProvider).valueOrNull ?? const {},
  );
  return switch (sort) {
    CollectionSort.name => albums
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    CollectionSort.songCount => albums
      ..sort((a, b) => b.songCount.compareTo(a.songCount)),
  };
});

/// Album artists, grouped on the album-artist tag (G36).
final albumArtistsProvider = FutureProvider<List<AlbumArtist>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final settings = ref.watch(settingsProvider);
  final sort = ref.watch(artistSortProvider);
  final artists = await ref.watch(databaseProvider).albumArtists(
        includeSingles: settings.includeSingles,
      );
  return switch (sort) {
    CollectionSort.name => artists
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    CollectionSort.songCount => artists
      ..sort((a, b) => b.songCount.compareTo(a.songCount)),
  };
});

final tagDelimitersProvider = Provider<TagDelimiters>((ref) {
  final delimiters = ref.watch(settingsProvider.select((s) => s.delimiters));
  final multipleArtists =
      ref.watch(settingsProvider.select((s) => s.multipleArtistsSupport));
  final multipleGenres =
      ref.watch(settingsProvider.select((s) => s.multipleGenresSupport));
  return TagDelimiters(
    artists: delimiters.artists,
    genres: delimiters.genres,
    artistWords: delimiters.artistWords,
    multipleArtists: multipleArtists,
    multipleGenres: multipleGenres,
  );
});

final allArtistsProvider = FutureProvider<List<Artist>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final delimiters = ref.watch(tagDelimitersProvider);
  final sort = ref.watch(artistSortProvider);
  var artists = await ref
      .watch(databaseProvider)
      .artists(delimiters: delimiters);
  artists = applyArtistArtwork(
    artists,
    ref.watch(artworkOverridesProvider).valueOrNull ?? const {},
  );
  return switch (sort) {
    CollectionSort.name => artists
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    CollectionSort.songCount => artists
      ..sort((a, b) => b.songCount.compareTo(a.songCount)),
  };
});

/// Artists sorted by play count (for the Artists home row, G21).
final artistGridProvider = FutureProvider<List<ArtistWithCount>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final delimiters = ref.watch(tagDelimitersProvider);
  final database = ref.watch(databaseProvider);
  final artists = await database.artistsWithCounts(delimiters: delimiters);
  return artists.where((a) => a.songCount > 0).toList()
    ..sort((a, b) => b.playCount.compareTo(a.playCount));
});

/// Albums not played recently, for the Forgotten albums home row (G21).
///
/// An album is "forgotten" when none of its songs have been played in the last
/// 30 days.
final forgottenAlbumsProvider = FutureProvider<List<Album>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final database = ref.watch(databaseProvider);
  final allAlbums = await database.albums();
  final allSongs = await database.songs();
  final byId = {for (final song in allSongs) song.id: song};
  final cutoff = DateTime.now().subtract(const Duration(days: 30));
  final forgotten = <Album>[];
  for (final album in allAlbums) {
    if (album.songIds.isEmpty) continue;
    final hasRecentPlay = album.songIds.any((id) {
      final lastPlayed = byId[id]?.lastPlayed;
      return lastPlayed != null && lastPlayed.isAfter(cutoff);
    });
    if (!hasRecentPlay) {
      forgotten.add(album);
      if (forgotten.length >= 20) break;
    }
  }
  return forgotten;
});

/// Artists not played recently, for the Forgotten artists home row (G21).
///
/// An artist is "forgotten" when none of their songs have been played in the
/// last 30 days.
final forgottenArtistsProvider = FutureProvider<List<ArtistWithCount>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final database = ref.watch(databaseProvider);
  final allArtists = await database.artistsWithCounts();
  final cutoff = DateTime.now().subtract(const Duration(days: 30));
  final forgotten = <ArtistWithCount>[];
  for (final artist in allArtists.where((a) => a.songCount > 0)) {
    if (artist.lastPlayed == null || artist.lastPlayed!.isBefore(cutoff)) {
      forgotten.add(artist);
      if (forgotten.length >= 15) break;
    }
  }
  return forgotten;
});


final allGenresProvider = FutureProvider<List<Genre>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final delimiters = ref.watch(tagDelimitersProvider);
  final sort = ref.watch(genreSortProvider);
  final genres = await ref
      .watch(databaseProvider)
      .genres(delimiters: delimiters);
  return switch (sort) {
    CollectionSort.name => genres
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    CollectionSort.songCount => genres
      ..sort((a, b) => b.songCount.compareTo(a.songCount)),
  };
});

final regularPlaylistsProvider = FutureProvider<List<Playlist>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final sort = ref.watch(playlistSortProvider);
  var playlists = await ref.watch(databaseProvider).playlists();
  playlists = applyPlaylistArtwork(
    playlists,
    ref.watch(artworkOverridesProvider).valueOrNull ?? const {},
  );
  return sortPlaylists(playlists, sort);
});

final pinnedItemsProvider = FutureProvider<List<PinnedItem>>((ref) async {
  ref.watch(libraryRevisionProvider);
  return ref.watch(databaseProvider).pinnedItems();
});

final favoritesProvider = FutureProvider<List<Song>>((ref) async {
  ref.watch(libraryRevisionProvider);
  return ref.watch(databaseProvider).songs(
        where: 'is_favorite = 1',
        orderBy: 'title COLLATE NOCASE',
      );
});

final smartPlaylistSongsProvider =
    FutureProvider.family<List<Song>, SmartPlaylist>((ref, playlist) async {
  ref.watch(libraryRevisionProvider);
  final database = ref.watch(databaseProvider);
  final settings = ref.watch(settingsProvider);
  final songs = await database.songs();
  return switch (playlist) {
    SmartPlaylist.favorites =>
      songs.where((s) => s.isFavorite).toList(),
    // The window is configurable (G46), so "Recently added" can mean the last
    // week or the last year instead of a fixed slice.
    SmartPlaylist.recentlyAdded =>
      recentlyAddedWithin(songs, settings.recentlyAddedCutoff.days),
    SmartPlaylist.recentlyPlayed =>
      recentlyPlayedWithin(songs, settings.recentlyPlayedCutoff.days),
    SmartPlaylist.mostPlayed => (songs..sort((a, b) => b.playCount.compareTo(a.playCount)))
        .where((s) => s.playCount > 0)
        .take(100)
        .toList(),
    SmartPlaylist.onRepeat => (songs..sort((a, b) => b.playCount.compareTo(a.playCount)))
        .take(40)
        .toList(),
    SmartPlaylist.forgotten => (songs
          ..sort((a, b) => (a.lastPlayed ?? DateTime(0))
              .compareTo(b.lastPlayed ?? DateTime(0))))
        .where((s) => s.playCount > 0)
        .take(100)
        .toList(),
    SmartPlaylist.hiddenGems => (songs
          ..sort((a, b) => a.playCount.compareTo(b.playCount)))
        .where((s) => s.playCount == 0)
        .take(100)
        .toList(),
  };
});

final albumSongsProvider =
    FutureProvider.family<List<Song>, (String, String)>((ref, key) async {
  ref.watch(libraryRevisionProvider);
  final albums = await ref.watch(allAlbumsProvider.future);
  final album = albums.firstWhere(
    (a) => a.name == key.$1 && a.artist == key.$2,
    orElse: () => const Album(name: '', artist: '', songCount: 0, duration: Duration.zero),
  );
  if (album.songIds.isEmpty) return const [];
  return ref.watch(databaseProvider).songsByIds(album.songIds);
});

final artistSongsProvider =
    FutureProvider.family<List<Song>, String>((ref, artist) async {
  ref.watch(libraryRevisionProvider);
  final delimiters = ref.watch(tagDelimitersProvider);
  final songs = await ref.watch(allSongsProvider.future);
  final target = artist.toLowerCase();
  return songs.where((s) {
    final split = splitArtists(s.artist, delimiters: delimiters);
    if (split.isEmpty) return target == 'unknown artist';
    return split.any((a) => a.toLowerCase() == target);
  }).toList();
});

final genreSongsProvider =
    FutureProvider.family<List<Song>, String>((ref, genre) async {
  ref.watch(libraryRevisionProvider);
  final delimiters = ref.watch(tagDelimitersProvider);
  final songs = await ref.watch(allSongsProvider.future);
  final target = genre.toLowerCase();
  return songs
      .where(
        (s) => splitGenres(s.genre, delimiters: delimiters)
            .any((g) => g.toLowerCase() == target),
      )
      .toList();
});

final playlistSongsProvider =
    FutureProvider.family<List<Song>, int>((ref, playlistId) async {
  ref.watch(libraryRevisionProvider);
  if (playlistId == Playlist.favoritesPlaylistId) {
    return ref.watch(favoritesProvider.future);
  }
  return ref.watch(databaseProvider).playlistSongs(playlistId);
});

/// A folder node in the folder browser.
class LibraryFolder {
  const LibraryFolder({
    required this.path,
    required this.name,
    required this.songCount,
    required this.childCount,
    this.isBlacklisted = false,
  });

  final String path;
  final String name;
  final int songCount;
  final int childCount;
  final bool isBlacklisted;
}

/// Discovers all internal and external storage roots on this device.
Future<List<String>> candidateScanFolders() async {
  final candidates = <String>[];
  if (Platform.isAndroid) {
    const internal = '/storage/emulated/0';
    if (await Directory(internal).exists()) {
      candidates.add(internal);
    }
    try {
      final storageDir = Directory('/storage');
      if (await storageDir.exists()) {
        await for (final entity
            in storageDir.list(recursive: false, followLinks: false)) {
          if (entity is! Directory) continue;
          final name = p.basename(entity.path);
          if (name == 'emulated' || name == 'self' || name.startsWith('.')) {
            continue;
          }
          candidates.add(entity.path);
        }
      }
    } catch (_) {
      // Some Android versions restrict listing /storage directly.
    }
    try {
      final external = await getExternalStorageDirectories();
      for (final dir in external ?? const <Directory>[]) {
        final marker = '${Platform.pathSeparator}Android${Platform.pathSeparator}data';
        final idx = dir.path.indexOf(marker);
        if (idx > 0) {
          final volumeRoot = dir.path.substring(0, idx);
          if (volumeRoot.isNotEmpty && await Directory(volumeRoot).exists()) {
            candidates.add(volumeRoot);
          }
        }
      }
    } catch (_) {
      // Not every device exposes external storage.
    }
    if (candidates.isEmpty) {
      for (final fallback in const [
        '/storage/emulated/0/Music',
        '/storage/emulated/0/Download',
      ]) {
        if (await Directory(fallback).exists()) candidates.add(fallback);
      }
    }
  }
  if (Platform.isIOS) {
    // iOS has no shared music folder: the app's own Documents directory is the
    // library, exposed to the Files app by UIFileSharingEnabled.
    try {
      final documents = await getApplicationDocumentsDirectory();
      candidates.add(documents.path);
    } catch (_) {
      // Documents is always present on iOS; ignore a platform channel miss.
    }
  }
  if (candidates.isEmpty) {
    final home = Platform.environment['HOME'];
    if (home != null && await Directory(p.join(home, 'Music')).exists()) {
      candidates.add(p.join(home, 'Music'));
    }
  }
  return candidates.toSet().toList();
}

/// Runs one scan pass.
///
/// Injected so the scan lifecycle (progress, the recorded `lastScan`, the
/// error path) can be tested without decoding real audio.
typedef ScanRunner = Future<ScanResult> Function({
  required List<String> roots,
  required Set<String> excluded,
  required Set<String> excludedSongs,
  void Function(ScanProgress)? onProgress,
});

/// Runs library scans and exposes progress to the UI.
class ScanController extends StateNotifier<ScanState> {
  ScanController(this._ref, {ScanRunner? scanRunner})
      : _scanRunner = scanRunner,
        super(const ScanState());

  final Ref _ref;
  final ScanRunner? _scanRunner;
  bool _starting = false;
  bool _cancelled = false;

  Future<void> scanAll() async {
    if (state.running || _starting) return;
    _starting = true;
    List<String> roots;
    try {
      final settings = _ref.read(settingsProvider);
      roots = settings.scanFolders;
      if (roots.isEmpty) {
        roots = await candidateScanFolders();
      }
    } catch (error) {
      _starting = false;
      if (mounted) state = ScanState(running: false, error: '$error');
      return;
    }
    await _runInternal(roots);
  }

  Future<void> run(List<String> roots) async {
    if (state.running || _starting) return;
    _starting = true;
    await _runInternal(roots);
  }

  Future<void> _runInternal(List<String> roots) async {
    _cancelled = false;
    state = ScanState(running: true, folders: roots);
    _starting = false;
    if (Platform.isAndroid) {
      try {
        await const MethodChannel('com.sayuri/playback')
            .invokeMethod<bool>('requestStoragePermission');
      } on MissingPluginException {
        // Ignored in tests and desktop hosts.
      } on PlatformException {
        // Continue best-effort even if permission check fails.
      }
    }
    if (_cancelled) {
      if (mounted) state = ScanState(running: false, folders: roots);
      return;
    }
    final database = _ref.read(databaseProvider);
    final excluded = {
      ...await database.blacklistedFolders(),
      ..._ref.read(settingsProvider).excludedFolders,
    };
    final excludedSongs = await database.blacklistedSongs();
    final runner = _scanRunner ??
        _defaultScanRunner(
          database,
          useMediaStoreArtwork:
              _ref.read(settingsProvider).useMediaStoreArtwork,
          onArtworkWarmed: () {
            if (mounted) _ref.read(libraryRevisionProvider.notifier).state++;
          },
        );
    try {
      final result = await runner(
        roots: roots,
        excluded: excluded,
        excludedSongs: excludedSongs,
        onProgress: (progress) {
          if (!_cancelled && mounted) state = state.copyWith(progress: progress);
        },
      );
      if (_cancelled) {
        if (mounted) state = ScanState(running: false, folders: roots);
        return;
      }
      // Record the run so the launch scan (G5) knows the library is fresh and
      // does not rescan on every start.
      await _ref
          .read(sharedPreferencesProvider)
          .setString(lastScanPreferenceKey, DateTime.now().toIso8601String());
      if (mounted) {
        state = ScanState(
          running: false,
          folders: roots,
          lastResult: result,
          progress: ScanProgress(scanned: 1, total: 1),
        );
        if (result.changed) {
          _ref.read(libraryRevisionProvider.notifier).state++;
        }
      }
    } catch (error) {
      if (mounted) {
        state = ScanState(running: false, folders: roots, error: '$error');
      }
    }
  }

  /// The production runner: real walk, real tags, real duration probes.
  static ScanRunner _defaultScanRunner(
    SayuriDatabase database, {
    required bool useMediaStoreArtwork,
    VoidCallback? onArtworkWarmed,
  }) {
    return ({
      required List<String> roots,
      required Set<String> excluded,
      required Set<String> excludedSongs,
      void Function(ScanProgress)? onProgress,
    }) async {
      // Oto's "Use MediaStore provided artworks": the MediaStore ingest is the
      // fast path, but its album art can be the wrong cover. Turning it off
      // walks the folders instead and reads each file's embedded/folder art.
      if (Platform.isAndroid && useMediaStoreArtwork) {
        try {
          final support = await getApplicationSupportDirectory();
          final artworkDir = p.join(support.path, 'artwork');
          final entries = await const MethodChannel('com.sayuri/playback')
              .invokeListMethod<Map<dynamic, dynamic>>(
            'scanMediaStore',
            {'artworkDir': artworkDir},
          );
          if (entries != null && entries.isNotEmpty) {
            final result = await MediaScanner(database: database)
                .ingestMediaStoreEntries(
              entries,
              roots: roots,
              excluded: excluded,
              excludedSongs: excludedSongs,
              onProgress: onProgress,
            );
            // Resolve uncached album artwork lazily in the background so the
            // library scan finishes in seconds on entry-level devices.
            unawaited(
              _warmMediaStoreArtwork(database, entries, artworkDir).then((wrote) {
                if (wrote) onArtworkWarmed?.call();
              }),
            );
            return result;
          }
        } on MissingPluginException {
          // Tests and non-Android hosts fall through to the Dart scanner.
        } on PlatformException {
          // Fall back to the Dart directory walk if MediaStore query fails.
        }
      }
      final probe = DurationProbe();
      try {
        return await MediaScanner(database: database, probe: probe).scan(
          roots,
          excluded: excluded,
          excludedSongs: excludedSongs,
          onProgress: onProgress,
        );
      } finally {
        await probe.dispose();
      }
    };
  }

  void cancel() {
    _cancelled = true;
    if (state.running && mounted) {
      state = state.copyWith(running: false);
    }
  }

  static Future<bool> _warmMediaStoreArtwork(
    SayuriDatabase database,
    List<Map<dynamic, dynamic>> entries,
    String artworkDir,
  ) async {
    const channel = MethodChannel('com.sayuri/playback');
    final seenAlbums = <int>{};
    final byAlbum = <int, List<String>>{};
    final ungrouped = <Map<dynamic, dynamic>>[];
    var wroteAny = false;

    for (final entry in entries) {
      final art = entry['artworkPath'] as String?;
      if (art != null && art.isNotEmpty) continue;
      final path = entry['path'] as String?;
      if (path == null || path.isEmpty) continue;
      final albumId = (entry['albumId'] as num?)?.toInt() ?? -1;
      if (albumId > 0) {
        (byAlbum[albumId] ??= []).add(path);
        if (seenAlbums.add(albumId)) {
          ungrouped.add(entry);
        }
      } else {
        ungrouped.add(entry);
      }
    }

    // Resolve in small concurrent chunks so MediaStoreScanner's worker pool
    // runs in parallel and SQLite commits one transaction per batch instead of
    // one fsync + stream rebuild per song.
    const batchSize = 8;
    for (var i = 0; i < ungrouped.length; i += batchSize) {
      final end = (i + batchSize).clamp(0, ungrouped.length);
      final chunk = ungrouped.sublist(i, end);
      final batchUpdates = <String, String>{};
      var missingPlugin = false;

      await Future.wait(chunk.map((entry) async {
        final path = entry['path'] as String?;
        if (path == null || path.isEmpty) return;
        final songId = (entry['songId'] as num?)?.toInt() ?? -1;
        final albumId = (entry['albumId'] as num?)?.toInt() ?? -1;
        try {
          final resolved = await channel.invokeMethod<String>(
            'resolveSongArtwork',
            {
              'songId': songId,
              'albumId': albumId,
              'songPath': path,
              'artworkDir': artworkDir,
            },
          );
          if (resolved != null && resolved.isNotEmpty) {
            final paths = albumId > 0 ? (byAlbum[albumId] ?? [path]) : [path];
            for (final p in paths) {
              batchUpdates[p] = resolved;
            }
          }
        } on MissingPluginException {
          missingPlugin = true;
        } on PlatformException {
          // Ignore single-track artwork errors.
        }
      }));

      if (missingPlugin) return wroteAny;
      if (batchUpdates.isNotEmpty) {
        await database.updateSongsArtworkBatch(batchUpdates);
        wroteAny = true;
      }
    }
    return wroteAny;
  }
}

class ScanState {
  const ScanState({
    this.running = false,
    this.folders = const [],
    this.progress,
    this.lastResult,
    this.error,
  });

  final bool running;
  final List<String> folders;
  final ScanProgress? progress;
  final ScanResult? lastResult;
  final String? error;

  double get fraction => progress?.fraction ?? 0;

  ScanState copyWith({
    bool? running,
    List<String>? folders,
    ScanProgress? progress,
    ScanResult? lastResult,
    String? error,
  }) =>
      ScanState(
        running: running ?? this.running,
        folders: folders ?? this.folders,
        progress: progress ?? this.progress,
        lastResult: lastResult ?? this.lastResult,
        error: error ?? this.error,
      );
}

final scanControllerProvider =
    StateNotifierProvider<ScanController, ScanState>((ref) => ScanController(ref));

/// Builds the folder tree from the current song paths.
final folderTreeProvider = FutureProvider<List<LibraryFolder>>((ref) async {
  ref.watch(libraryRevisionProvider);
  final songs = await ref.watch(allSongsProvider.future);
  final settings = ref.watch(settingsProvider);
  var roots = settings.scanFolders;
  if (roots.isEmpty) {
    roots = await candidateScanFolders();
  }
  final folders = <String, LibraryFolder>{};
  for (final root in roots) {
    folders[root] = LibraryFolder(
      path: root,
      name: p.basename(root),
      songCount: 0,
      childCount: 0,
    );
  }
  for (final song in songs) {
    final relative = _relativeToRoots(song.path, roots);
    if (relative == null) continue;
    final parent = p.dirname(song.path);
    final existing = folders[parent];
    folders[parent] = LibraryFolder(
      path: parent,
      name: p.basename(parent),
      songCount: (existing?.songCount ?? 0) + 1,
      childCount: existing?.childCount ?? 0,
    );
  }
  // Fold accumulated child counts up the tree.
  final sorted = folders.keys.toList()..sort((a, b) => b.length.compareTo(a.length));
  for (final path in sorted) {
    final node = folders[path];
    if (node == null) continue;
    final parent = p.dirname(path);
    final parentNode = folders[parent];
    if (parentNode == null) continue;
    folders[parent] = LibraryFolder(
      path: parent,
      name: parentNode.name,
      songCount: parentNode.songCount,
      childCount: parentNode.childCount + node.childCount + (node.songCount > 0 ? 1 : 0),
    );
  }
  final list = folders.values
      .where((f) => f.songCount > 0 || f.childCount > 0)
      .toList();
  return sortFolders(list, ref.watch(folderSortProvider));
});

String? _relativeToRoots(String path, List<String> roots) {
  for (final root in roots) {
    if (path.startsWith(root)) return path.substring(root.length);
  }
  return null;
}

/// Songs that live directly inside [path] (not in subfolders).
final folderSongsProvider =
    FutureProvider.family<List<Song>, String>((ref, path) async {
  ref.watch(libraryRevisionProvider);
  final songs = await ref.watch(allSongsProvider.future);
  return songs.where((s) => p.dirname(s.path) == path).toList();
});

/// Direct children folders of [path].
final folderChildrenProvider =
    FutureProvider.family<List<LibraryFolder>, String>((ref, path) async {
  final tree = await ref.watch(folderTreeProvider.future);
  final children = tree.where((f) => p.dirname(f.path) == path).toList();
  return sortFolders(children, ref.watch(folderSortProvider));
});

/// Search across songs, albums, artists, genres and playlists.
class SearchResults {
  const SearchResults({
    this.songs = const [],
    this.albums = const [],
    this.artists = const [],
    this.genres = const [],
    this.playlists = const [],
  });

  final List<Song> songs;
  final List<Album> albums;
  final List<Artist> artists;
  final List<Genre> genres;
  final List<Playlist> playlists;

  bool get isEmpty =>
      songs.isEmpty &&
      albums.isEmpty &&
      artists.isEmpty &&
      genres.isEmpty &&
      playlists.isEmpty;

  int get total =>
      songs.length + albums.length + artists.length + genres.length + playlists.length;
}

final searchQueryProvider = StateProvider<String>((ref) => '');

final searchResultsProvider = FutureProvider<SearchResults>((ref) async {
  final query = ref.watch(searchQueryProvider).trim();
  if (query.isEmpty) return const SearchResults();
  final lower = query.toLowerCase();
  bool matches(String? value) =>
      value != null && value.toLowerCase().contains(lower);

  final songs = await ref.watch(allSongsProvider.future);
  final albums = await ref.watch(allAlbumsProvider.future);
  final artists = await ref.watch(allArtistsProvider.future);
  final genres = await ref.watch(allGenresProvider.future);
  final playlists = await ref.watch(regularPlaylistsProvider.future);
  final favorites = List<Playlist>.of(playlists);
  return SearchResults(
    songs: songs
        .where((s) =>
            matches(s.title) ||
            matches(s.artist) ||
            matches(s.album) ||
            matches(s.genre))
        .take(100)
        .toList(),
    albums: albums.where((a) => matches(a.name) || matches(a.artist)).take(30).toList(),
    artists: artists.where((a) => matches(a.name)).take(30).toList(),
    genres: genres.where((g) => matches(g.name)).take(30).toList(),
    playlists: favorites.where((p) => matches(p.name)).take(30).toList(),
  );
});

/// Mutations shared by the UI for playlists, pins, favourites and tags.
class LibraryActions {
  LibraryActions(this._db, this._ref);

  final SayuriDatabase _db;
  final Ref _ref;

  void _bump() => _ref.read(libraryRevisionProvider.notifier).state++;

  Future<int> createPlaylist(String name, {String? description}) async {
    final id = await _db.createPlaylist(name, description: description);
    _bump();
    return id;
  }

  Future<void> renamePlaylist(int id, String name) async {
    await _db.renamePlaylist(id, name);
    _bump();
  }

  Future<void> deletePlaylist(int id) async {
    await _db.deletePlaylist(id);
    _bump();
  }

  Future<void> favoritePlaylist(int id, bool favorite) async {
    await _db.setPlaylistFavorite(id, favorite);
    _bump();
  }

  Future<void> addToPlaylist(int playlistId, List<int> songIds) async {
    await _db.addToPlaylist(playlistId, songIds);
    _bump();
  }

  Future<void> removeFromPlaylist(int playlistId, int songId) async {
    await _db.removeFromPlaylist(playlistId, songId);
    _bump();
  }

  Future<void> reorderPlaylist(int playlistId, List<int> songIds) async {
    await _db.reorderPlaylist(playlistId, songIds);
    _bump();
  }

  /// Removes duplicate songs from a playlist (G33).
  Future<int> removeDuplicateSongs(int playlistId) async {
    final removed = await _db.removeDuplicatePlaylistSongs(playlistId);
    if (removed > 0) _bump();
    return removed;
  }

  /// Stores a custom cover for an album, artist or playlist (G37).
  Future<void> setArtworkOverride(
    String kind,
    String key,
    String? path,
  ) async {
    await _db.setArtworkOverride(kind, key, path);
    _bump();
  }

  /// Deletes the selected files from the device and the library (G34).
  Future<DeletionReport> deleteFromDevice(List<Song> songs) async {
    final report = await SongDeletionService(_db).deleteSongs(songs);
    _bump();
    return report;
  }

  Future<void> toggleFavorite(Song song) async {
    await _db.setFavorite(song.id, !song.isFavorite);
    _bump();
  }

  Future<void> setFavorites(List<Song> songs, bool favorite) async {
    if (songs.isEmpty) return;
    await _db.setFavorites([for (final s in songs) s.id], favorite);
    _bump();
  }

  Future<void> pin(String type, String itemId) async {
    await _db.pin(type, itemId);
    _bump();
  }

  Future<void> unpin(String type, String itemId) async {
    await _db.unpin(type, itemId);
    _bump();
  }

  Future<void> setFolderBlacklisted(String path, bool blacklisted) async {
    final normalized = p.normalize(path);
    await _db.setFolderBlacklisted(normalized, blacklisted);
    if (normalized != path) {
      await _db.setFolderBlacklisted(path, blacklisted);
    }
    if (blacklisted) {
      await _db.removeSongsUnderFolder(normalized);
    }
    _bump();
    if (!blacklisted) {
      final scanner = _ref.read(scanControllerProvider.notifier);
      if (!_ref.read(scanControllerProvider).running) {
        unawaited(scanner.scanAll());
      }
    }
  }

  Future<void> setSongBlacklisted(String path, bool blacklisted) async {
    await setSongsBlacklisted([path], blacklisted);
  }

  Future<void> setSongsBlacklisted(List<String> paths, bool blacklisted) async {
    if (paths.isEmpty) return;
    await _db.setSongsBlacklisted(paths, blacklisted);
    if (blacklisted) {
      await _db.removeSongsByPaths(paths);
    }
    _bump();
  }

  /// Blacklists every track in [album] in a single transaction and refresh.
  Future<List<String>> blacklistAlbum(Album album) async {
    if (album.songIds.isEmpty) return const [];
    final songs = await _db.songsByIds(album.songIds);
    final paths = [for (final s in songs) s.path];
    if (paths.isEmpty) return const [];
    await setSongsBlacklisted(paths, true);
    return paths;
  }
}

final libraryActionsProvider = Provider<LibraryActions>(
  (ref) => LibraryActions(ref.watch(databaseProvider), ref),
);

/// Whether a library folder is currently blacklisted.
final folderRulesProvider = FutureProvider<Map<String, bool>>((ref) {
  ref.watch(libraryRevisionProvider);
  return ref.watch(databaseProvider).folderRules();
});

/// Paths of individually blacklisted songs.
final blacklistedSongsProvider = FutureProvider<Set<String>>((ref) {
  ref.watch(libraryRevisionProvider);
  return ref.watch(databaseProvider).blacklistedSongs();
});

/// Counts used by settings and the empty state.
final librarySummaryProvider = FutureProvider<LibrarySummary>((ref) async {
  final songs = await ref.watch(allSongsProvider.future);
  final albums = await ref.watch(allAlbumsProvider.future);
  final artists = await ref.watch(allArtistsProvider.future);
  return LibrarySummary(
    songs: songs.length,
    albums: albums.length,
    artists: artists.length,
    duration: songs.fold(
      Duration.zero,
      (total, song) => total + song.duration,
    ),
    formats: {
      for (final song in songs)
        if (song.format != null) song.format!.toUpperCase(),
    }.toList()
      ..sort(),
  );
});

class LibrarySummary {
  const LibrarySummary({
    required this.songs,
    required this.albums,
    required this.artists,
    required this.duration,
    required this.formats,
  });

  final int songs;
  final int albums;
  final int artists;
  final Duration duration;
  final List<String> formats;
}

/// The canonical bottom navigation order.
const List<String> bottomNavOrder = [
  'home',
  'songs',
  'albums',
  'artists',
  'genres',
  'playlists',
  'folders',
];
