import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/database/sayuri_database.dart';
import '../../player/data/audio_engine.dart';
import '../../player/data/media_kit_engine.dart';
import '../../tags/data/tag_io.dart';
import 'artwork_cache.dart';

/// Progress reported while a scan runs.
class ScanProgress {
  const ScanProgress({
    required this.scanned,
    required this.total,
    this.currentPath,
  });

  final int scanned;
  final int total;
  final String? currentPath;

  double get fraction => total == 0 ? 0 : (scanned / total).clamp(0.0, 1.0);
}

/// The outcome of one scan.
class ScanResult {
  const ScanResult({
    required this.added,
    required this.updated,
    required this.removed,
    required this.skipped,
    required this.errors,
    this.changed = true,
  });

  final int added;
  final int updated;
  final int removed;
  final int skipped;
  final List<String> errors;

  /// Whether any rows were actually inserted, modified, or deleted in the DB.
  final bool changed;

  int get total => added + updated + removed;

  String describe() {
    final parts = <String>[
      if (added > 0) '$added added',
      if (updated > 0) '$updated updated',
      if (removed > 0) '$removed removed',
      if (skipped > 0) '$skipped skipped',
      if (errors.isNotEmpty) '${errors.length} unreadable',
    ];
    return parts.isEmpty ? 'Library is up to date' : parts.join(' · ');
  }
}

/// Probes the duration of a file with libmpv/FFmpeg.
///
/// The platform player does not exist on desktop, and it cannot open every
/// mobile format, so the probe uses the universal engine on every platform.
class DurationProbe {
  AudioEngine? _engine;

  Future<Duration?> probe(String path) async {
    final engine = _engine ??= FfmpegAudioEngine();
    try {
      await engine.load(path);
      return engine.duration;
    } catch (_) {
      return null;
    }
  }

  Future<void> dispose() async {
    await _engine?.dispose();
    _engine = null;
  }

  /// The engine used for probing, for callers that want to reuse it.
  AudioEngine? get engine => _engine;
}

/// Walks the configured folders, reads embedded tags and upserts every song.
class MediaScanner {
  MediaScanner({
    required this.database,
    DurationProbe? probe,
    this.probeDurations = true,
    Directory? artworkDirectory,
    String? Function(Directory folder)? folderArtworkFinder,
  })  : _probe = probe,
        _artworkDirectory = artworkDirectory,
        _folderArtworkFinder = folderArtworkFinder ?? findFolderArtwork;

  final SayuriDatabase database;
  final DurationProbe? _probe;
  final bool probeDurations;

  /// Resolves a folder cover; injected by tests that need to count lookups.
  final String? Function(Directory folder) _folderArtworkFinder;

  /// Folder covers already resolved during this scan, keyed by folder path.
  ///
  /// Every song without embedded art asks for its parent folder's cover, and
  /// without this each track re-listed the same directory synchronously on
  /// the UI isolate: a 20-track album folder meant 20 listings.
  final Map<String, String?> _folderCovers = {};

  /// Where embedded covers are cached, or null to use the app support
  /// directory.
  ///
  /// Injected by tests so the file `artworkPath` names can be checked without
  /// a plugin; path_provider resolves the real directory on Windows as well
  /// as the other targets.
  final Directory? _artworkDirectory;
  Directory? _resolvedArtworkDir;
  bool _artworkDirResolved = false;

  bool _cancelRequested = false;

  void cancel() => _cancelRequested = true;

  /// Resolves and caches the artwork directory for the current scan.
  Future<Directory?> _artworkDirectoryForScan() async {
    if (_artworkDirectory != null) return _artworkDirectory;
    if (_artworkDirResolved) return _resolvedArtworkDir;
    _artworkDirResolved = true;
    try {
      final support = await getApplicationSupportDirectory();
      return _resolvedArtworkDir = Directory(p.join(support.path, 'artwork'));
    } catch (_) {
      return null;
    }
  }

  /// Scans [roots] recursively, honouring [excluded] (blacklisted) folder
  /// prefixes and [excludedSongs] (blacklisted song paths).
  Future<ScanResult> scan(
    List<String> roots, {
    Set<String> excluded = const {},
    Set<String> excludedSongs = const {},
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    _artworkDirResolved = false;
    _resolvedArtworkDir = null;
    // A new scan sees the current disk, so a cover added since the last pass
    // must be found again.
    _folderCovers.clear();
    final files = <File>[];
    final errors = <String>[];
    final normalizedExcluded = excluded.map(_normalizeDir).toSet();
    final seenDirs = <String>{};

    for (final root in roots) {
      final rootDir = Directory(root);
      if (!await rootDir.exists()) {
        errors.add('Folder not found: $root');
        continue;
      }
      final normalizedRoot = _normalizeDir(root);
      final stack = <Directory>[rootDir];
      while (stack.isNotEmpty) {
        if (_cancelRequested) break;
        final dir = stack.removeLast();
        final dirPath = _normalizeDir(dir.path);
        if (!seenDirs.add(dirPath)) continue;
        if (_isExcludedDir(dirPath, normalizedExcluded)) continue;
        final isExplicitRoot = dirPath == normalizedRoot;
        if (!isExplicitRoot && _isProtectedOrHidden(dirPath)) continue;
        if (!isExplicitRoot && File(p.join(dirPath, '.nomedia')).existsSync()) {
          continue;
        }
        try {
          await for (final entity
              in dir.list(recursive: false, followLinks: false)) {
            if (_cancelRequested) break;
            if (entity is Directory) {
              stack.add(entity);
            } else if (entity is File) {
              final path = entity.path;
              if (excludedSongs.contains(path)) continue;
              if (_isExcludedDir(p.dirname(path), normalizedExcluded)) continue;
              if (!AudioFormat.isSupportedAudioFile(entity)) continue;
              if (p.basename(path).startsWith('.')) continue;
              files.add(entity);
            }
          }
        } catch (error) {
          // Record unreadable directories (e.g. Android/data) without aborting
          // the rest of the recursive scan.
          if (isExplicitRoot) {
            errors.add('Could not read $root: $error');
          }
        }
      }
      if (_cancelRequested) break;
    }

    final knownStats = await database.knownFileStats();
    var added = 0;
    var updated = 0;
    var skipped = 0;
    final seenPaths = <String>{};
    final toIngest = <File>[];

    for (final file in files) {
      if (_cancelRequested) break;
      seenPaths.add(file.path);
      final existing = knownStats[file.path];
      if (existing != null) {
        try {
          final stat = file.statSync();
          final fileModMs = stat.modified.millisecondsSinceEpoch;
          // Only skip when the file is older than the recorded scan by >2 s
          // (handles FAT32 2-second timestamp granularity and same-ms tests).
          final artOk = existing.artworkPath == null ||
              existing.artworkPath!.isEmpty ||
              File(existing.artworkPath!).existsSync();
          if (stat.size == existing.sizeBytes &&
              existing.dateModifiedMs - fileModMs > 2000 &&
              artOk) {
            updated++;
            continue;
          }
        } catch (_) {
          // Fall through to full read if stat fails.
        }
      }
      toIngest.add(file);
    }

    // Parallel isolate pool for tag parsing: saturates multi-core I/O + CPU
    // without blocking the UI isolate, then commits in larger DB waves.
    const chunkSize = 32;
    final concurrency = Platform.numberOfProcessors.clamp(2, 4);
    final chunks = <List<File>>[];
    for (var start = 0; start < toIngest.length; start += chunkSize) {
      final end = (start + chunkSize).clamp(0, toIngest.length);
      chunks.add(toIngest.sublist(start, end));
    }

    var processed = 0;
    for (var wave = 0; wave < chunks.length; wave += concurrency) {
      if (_cancelRequested) break;
      final waveEnd = (wave + concurrency).clamp(0, chunks.length);
      final waveChunks = chunks.sublist(wave, waveEnd);
      onProgress?.call(ScanProgress(
        scanned: updated + processed,
        total: files.length,
        currentPath: waveChunks.first.first.path,
      ));

      final waveResults = await Future.wait([
        for (final chunk in waveChunks)
          readTagsBatchOffThread(chunk.map((f) => f.path).toList()),
      ]);

      final batch = <SongDraft>[];
      for (var c = 0; c < waveChunks.length; c++) {
        final chunk = waveChunks[c];
        final tagResults = waveResults[c];
        for (var j = 0; j < chunk.length; j++) {
          if (_cancelRequested) break;
          final file = chunk[j];
          final res = tagResults[j];
          if (res.error != null || res.tags == null) {
            skipped++;
            errors.add('${p.basename(file.path)}: ${res.error ?? 'unreadable'}');
            continue;
          }
          try {
            final draft = await _buildDraft(file, res.tags!, res.sizeBytes);
            batch.add(draft);
            if (knownStats.containsKey(file.path)) {
              updated++;
            } else {
              added++;
            }
          } catch (error) {
            skipped++;
            errors.add('${p.basename(file.path)}: $error');
          }
        }
        processed += chunk.length;
      }
      if (batch.isNotEmpty) {
        await database.upsertSongs(batch);
      }
      // Hand the event loop back once per wave so progress renders and cancel
      // requests land without paying a frame-tick delay on every single file.
      await _yieldToEventLoop();
    }

    final removed = _cancelRequested
        ? 0
        : await _prune(roots, seenPaths, normalizedExcluded, excludedSongs);
    if (!_cancelRequested) {
      // Covers nothing references any more (a removed song, or one written by
      // the old path-keyed cache) would otherwise sit in app data forever.
      await _pruneArtwork();
    }
    onProgress?.call(ScanProgress(scanned: files.length, total: files.length));
    return ScanResult(
      added: added,
      updated: updated,
      removed: removed,
      skipped: skipped,
      errors: errors,
      changed: added > 0 || removed > 0 || toIngest.isNotEmpty,
    );
  }

  /// Yields to the event loop, not just the microtask queue.
  ///
  /// `scheduleMicrotask` (or an `async` call that never suspends) only drains
  /// queued microtasks, so frames still would not run; a zero-length timer
  /// resumes on a later event-loop turn, which is where frame work happens.
  static Future<void> _yieldToEventLoop() =>
      Future<void>.delayed(Duration.zero);

  static String _normalizeDir(String path) => p.normalize(path);

  static bool _isUnderDir(String path, String dir) {
    final normPath = _normalizeDir(path);
    final normDir = _normalizeDir(dir);
    return normPath == normDir ||
        normPath.startsWith('$normDir${Platform.pathSeparator}');
  }

  static bool _isExcludedDir(String dirPath, Set<String> excluded) {
    for (final ex in excluded) {
      if (_isUnderDir(dirPath, ex)) {
        return true;
      }
    }
    return false;
  }

  static bool _isProtectedOrHidden(String dirPath) {
    final name = p.basename(dirPath);
    if (name.startsWith('.')) return true;
    final norm = dirPath.replaceAll('\\', '/');
    return norm.endsWith('/Android/data') ||
        norm.endsWith('/Android/obb') ||
        norm.contains('/Android/data/') ||
        norm.contains('/Android/obb/');
  }

  /// Removes entries under the scanned roots that no longer exist on disk or
  /// are now excluded/blacklisted.
  ///
  /// Roots that neither exist on disk nor produced any seen entries (e.g. an
  /// unmounted SD card or unavailable storage) are skipped so listening stats
  /// (`play_count`, `last_played`, `play_events`) and favorites are never wiped.
  Future<int> _prune(
    List<String> roots,
    Set<String> seen,
    Set<String> excluded,
    Set<String> excludedSongs,
  ) async {
    final normalizedRoots = roots.map(_normalizeDir).toList();
    final reachableRoots = <String>{
      for (final root in normalizedRoots)
        if (Directory(root).existsSync() ||
            seen.any((path) => _isUnderDir(path, root)))
          root,
    };
    final stale = <int>[];
    for (final song in await database.songIdsAndPaths()) {
      if (excludedSongs.contains(song.path) ||
          _isExcludedDir(p.dirname(song.path), excluded)) {
        stale.add(song.id);
        continue;
      }
      if (seen.contains(song.path)) continue;
      String? bestRoot;
      for (final root in normalizedRoots) {
        if (_isUnderDir(song.path, root) &&
            (bestRoot == null || root.length > bestRoot.length)) {
          bestRoot = root;
        }
      }
      if (bestRoot == null || !reachableRoots.contains(bestRoot)) continue;
      if (!File(song.path).existsSync()) stale.add(song.id);
    }
    if (stale.isNotEmpty) await database.removeSongs(stale);
    return stale.length;
  }

  /// Deletes cached covers that no song in the database references.
  ///
  /// Runs after the scan has upserted every song under the scanned roots, so
  /// the reference set is current. Songs outside those roots keep their rows,
  /// so their covers stay referenced and are kept.
  Future<void> _pruneArtwork() async {
    final directory = await _artworkDirectoryForScan();
    if (directory == null || !await directory.exists()) return;
    final referenced = <String>{
      for (final art in await database.artworkPaths()) p.normalize(art),
    };
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) continue;
        if (referenced.contains(p.normalize(entity.path))) continue;
        try {
          await entity.delete();
        } catch (_) {
          // A locked file can be retried on the next scan.
        }
      }
    } catch (_) {
      // An unreadable cache directory must not fail the scan.
    }
  }

  /// Ingests pre-indexed records from Android's MediaStore in batches.
  Future<ScanResult> ingestMediaStoreEntries(
    List<Map<dynamic, dynamic>> entries, {
    required List<String> roots,
    Set<String> excluded = const {},
    Set<String> excludedSongs = const {},
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
    _artworkDirResolved = false;
    _resolvedArtworkDir = null;
    _folderCovers.clear();

    final normalizedExcluded = excluded.map(_normalizeDir).toSet();
    final normalizedRoots = roots.map(_normalizeDir).toList();
    final knownStats = await database.knownFileStats();

    var added = 0;
    var updated = 0;
    var skipped = 0;
    final errors = <String>[];
    final seenPaths = <String>{};
    final drafts = <SongDraft>[];

    for (var i = 0; i < entries.length; i++) {
      if (_cancelRequested) break;
      final entry = entries[i];
      final path = entry['path'] as String?;
      if (path == null || path.isEmpty) continue;
      if (excludedSongs.contains(path)) continue;
      final mimeType = entry['mimeType'] as String?;
      if (mimeType != null &&
          mimeType.toLowerCase().startsWith('video/')) {
        continue;
      }
      if (!AudioFormat.isSupported(path)) continue;
      if (p.basename(path).startsWith('.')) continue;

      final dirPath = _normalizeDir(p.dirname(path));
      if (_isProtectedOrHidden(dirPath)) continue;
      if (_isExcludedDir(dirPath, normalizedExcluded)) continue;
      final underRoot = normalizedRoots.isEmpty ||
          normalizedRoots.any(
            (root) => dirPath == root || dirPath.startsWith('$root${Platform.pathSeparator}'),
          );
      if (!underRoot) continue;

      seenPaths.add(path);
      final sizeBytes = (entry['sizeBytes'] as num?)?.toInt() ?? 0;
      final dateModifiedMs = (entry['dateModifiedMs'] as num?)?.toInt() ?? 0;
      final existing = knownStats[path];
      var artworkPath = entry['artworkPath'] as String?;
      // Preserve lazily-resolved artwork if MediaStore didn't report one yet.
      if ((artworkPath == null || artworkPath.isEmpty) &&
          existing?.artworkPath != null &&
          existing!.artworkPath!.isNotEmpty &&
          File(existing.artworkPath!).existsSync()) {
        artworkPath = existing.artworkPath;
      }
      if (existing != null &&
          existing.sizeBytes == sizeBytes &&
          dateModifiedMs <= existing.dateModifiedMs + 2000 &&
          (existing.artworkPath ?? '') == (artworkPath ?? '')) {
        updated++;
        continue;
      }

      final durationMs = (entry['durationMs'] as num?)?.toInt() ?? 0;
      final duration =
          durationMs > 0 ? Duration(milliseconds: durationMs) : null;
      final extension = p.extension(path).replaceFirst('.', '').toLowerCase();
      final fallbackTitle = p.basenameWithoutExtension(path);
      final rawTitle = entry['title'] as String?;
      final artist = entry['artist'] as String?;
      final albumArtist = entry['albumArtist'] as String?;
      final bitrate = (entry['bitrate'] as num?)?.toInt() ??
          _estimateBitrate(const AudioTags(), duration, sizeBytes);

      drafts.add(SongDraft(
        path: path,
        title: _cleanTitle(rawTitle) ?? fallbackTitle,
        artist: artist,
        albumArtist: albumArtist ?? artist,
        album: entry['album'] as String?,
        genre: entry['genre'] as String?,
        year: (entry['year'] as num?)?.toInt(),
        trackNumber: (entry['trackNumber'] as num?)?.toInt(),
        discNumber: (entry['discNumber'] as num?)?.toInt(),
        duration: duration,
        sizeBytes: sizeBytes,
        bitrate: bitrate,
        format: extension,
        artworkPath: artworkPath,
      ));
      if (existing != null) {
        updated++;
      } else {
        added++;
      }
    }

    if (drafts.isNotEmpty && !_cancelRequested) {
      onProgress?.call(ScanProgress(
        scanned: 0,
        total: drafts.length,
        currentPath: drafts.first.path,
      ));
      // Commit all drafts in a single SQLite transaction so we pay one fsync
      // and one existing-path query instead of per-chunk table scans.
      await database.upsertSongs(drafts);
      await _yieldToEventLoop();
    }

    final removed = _cancelRequested
        ? 0
        : await _prune(roots, seenPaths, normalizedExcluded, excludedSongs);
    if (!_cancelRequested) {
      await _pruneArtwork();
    }
    onProgress?.call(ScanProgress(scanned: drafts.length, total: drafts.length));
    return ScanResult(
      added: added,
      updated: updated,
      removed: removed,
      skipped: skipped,
      errors: errors,
      changed: drafts.isNotEmpty || removed > 0,
    );
  }

  Future<SongDraft> _buildDraft(
    File file,
    AudioTags tags,
    int sizeBytes,
  ) async {
    final extension = p.extension(file.path).replaceFirst('.', '').toLowerCase();
    // A fragmented MP4 (moof/mfra) carries a zero `mvhd` duration, and a
    // failed tag probe also reads as zero; only a positive tag duration can be
    // trusted, otherwise ask the decoder. Without this, every fragmented E-AC-3
    // or ALAC track indexed as a 0:00 song and was excluded by the duration
    // filter.
    final tagDuration = tags.duration;
    final duration = tagDuration != null && tagDuration > Duration.zero
        ? tagDuration
        : await _probeDuration(file, tags);
    final fallbackTitle = p.basenameWithoutExtension(file.path);
    final artworkPath = await _writeArtwork(file, tags);
    return SongDraft(
      path: file.path,
      title: _cleanTitle(tags.title) ?? fallbackTitle,
      artist: tags.artist,
      albumArtist: tags.albumArtist ?? tags.artist,
      album: tags.album,
      genre: tags.genre,
      year: tags.year,
      trackNumber: tags.trackNumber,
      discNumber: tags.discNumber,
      composer: tags.composer,
      releaseType: tags.releaseType,
      duration: duration,
      sizeBytes: sizeBytes,
      bitrate: tags.bitrate ?? _estimateBitrate(tags, duration, sizeBytes),
      sampleRate: tags.sampleRate,
      channels: tags.channels,
      format: extension,
      artworkPath: artworkPath,
      replayGainTrack: tags.replayGainTrack,
      replayGainAlbum: tags.replayGainAlbum,
    );
  }

  String? _cleanTitle(String? title) {
    if (title == null) return null;
    final trimmed = title.trim();
    // Strip a leading track number such as "01 - " or "03.".
    final stripped = trimmed.replaceFirst(RegExp(r'^\d{1,3}\s*[-.)]\s*'), '');
    return stripped.isEmpty ? null : stripped;
  }

  int? _estimateBitrate(AudioTags tags, Duration? duration, int size) {
    if (duration == null || duration.inMilliseconds <= 0 || size <= 0) {
      return null;
    }
    return ((size * 8) / duration.inMilliseconds * 1000 / 1000).round();
  }

  Future<Duration?> _probeDuration(File file, AudioTags tags) async {
    if (!probeDurations || _probe == null) return null;
    return _probe.probe(file.path);
  }

  /// Copies embedded artwork into the cache directory, keyed by the image
  /// bytes, or falls back to a folder cover image (`cover.jpg`, `folder.png`,
  /// etc.) in place.
  ///
  /// The copy is what `artworkPath` names, so the flyout, the widgets and
  /// the lists all read one file that stays put after the source does not.
  /// Because the name comes from the content, every track sharing a cover
  /// shares one file instead of duplicating it.
  Future<String?> _writeArtwork(File file, AudioTags tags) async {
    final bytes = tags.artwork;
    final mime = tags.artworkMime;
    if (bytes == null || bytes.isEmpty) {
      return _folderCover(file.parent);
    }
    final artworkDir = await _artworkDirectoryForScan();
    if (artworkDir == null) return _folderCover(file.parent);
    await artworkDir.create(recursive: true);
    final out = File(
      p.join(artworkDir.path, artworkCacheFileName(bytes, mime: mime)),
    );
    if (!await out.exists()) {
      // Oversized covers are shrunk first (on a background isolate); the name
      // carries the cap, so a rescan that finds the file skips the decode
      // entirely.
      final fitted = await fitArtworkForCache(bytes, mime: mime);
      await out.writeAsBytes(fitted);
    }
    return out.path;
  }

  /// The folder cover for [directory], listed at most once per scan.
  String? _folderCover(Directory directory) {
    final key = p.normalize(directory.path);
    if (_folderCovers.containsKey(key)) return _folderCovers[key];
    return _folderCovers[key] = _folderArtworkFinder(directory);
  }

  static const _coverNames = {
    'cover.jpg',
    'cover.jpeg',
    'cover.png',
    'folder.jpg',
    'folder.jpeg',
    'folder.png',
    'album.jpg',
    'album.jpeg',
    'album.png',
    'front.jpg',
    'front.jpeg',
    'front.png',
    'artwork.jpg',
    'artwork.jpeg',
    'artwork.png',
  };

  /// Looks for a standard album cover image in [directory].
  static String? findFolderArtwork(Directory directory) {
    try {
      if (!directory.existsSync()) return null;
      for (final entity in directory.listSync(followLinks: false)) {
        if (entity is! File) continue;
        if (_coverNames.contains(p.basename(entity.path).toLowerCase())) {
          return entity.path;
        }
      }
    } catch (_) {
      // Ignore unreadable directories.
    }
    return null;
  }
}
