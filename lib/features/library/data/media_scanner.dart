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
  });

  final int added;
  final int updated;
  final int removed;
  final int skipped;
  final List<String> errors;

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

  bool _cancelRequested = false;

  void cancel() => _cancelRequested = true;

  /// Scans [roots] recursively, honouring [excluded] (blacklisted) folder
  /// prefixes and [excludedSongs] (blacklisted song paths).
  Future<ScanResult> scan(
    List<String> roots, {
    Set<String> excluded = const {},
    Set<String> excludedSongs = const {},
    void Function(ScanProgress progress)? onProgress,
  }) async {
    _cancelRequested = false;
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
              if (!AudioFormat.isSupported(path)) continue;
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

    final known = (await database.knownPaths()).toSet();
    var added = 0;
    var updated = 0;
    var skipped = 0;
    final seenPaths = <String>{};

    for (var i = 0; i < files.length; i++) {
      if (_cancelRequested) break;
      final file = files[i];
      onProgress?.call(ScanProgress(
        scanned: i,
        total: files.length,
        currentPath: file.path,
      ));
      seenPaths.add(file.path);
      try {
        final wasKnown = known.contains(file.path);
        await _ingest(file);
        if (wasKnown) {
          updated++;
        } else {
          added++;
        }
      } catch (error) {
        skipped++;
        errors.add('${p.basename(file.path)}: $error');
      }
      // Hand the event loop back between files. Reading tags and probing a
      // duration is synchronous work on the UI isolate, and a scan of a large
      // library would otherwise hold the loop long enough to drop frames. A
      // zero-length timer lets the engine render the progress just reported
      // and lets a cancel request land.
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

  static bool _isExcludedDir(String dirPath, Set<String> excluded) {
    final norm = _normalizeDir(dirPath);
    for (final ex in excluded) {
      if (norm == ex || norm.startsWith('$ex${Platform.pathSeparator}')) {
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
  Future<int> _prune(
    List<String> roots,
    Set<String> seen,
    Set<String> excluded,
    Set<String> excludedSongs,
  ) async {
    final stale = <int>[];
    for (final song in await database.songs()) {
      if (excludedSongs.contains(song.path) ||
          _isExcludedDir(p.dirname(song.path), excluded)) {
        stale.add(song.id);
        continue;
      }
      if (seen.contains(song.path)) continue;
      final underRoot = roots.any((root) => song.path.startsWith(root));
      if (!underRoot) continue;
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
      for (final song in await database.songs())
        if (song.artworkPath != null) p.normalize(song.artworkPath!),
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

  Future<void> _ingest(File file) async {
    // Parsed on a worker isolate: the FLAC/Ogg readers can pull tens of
    // megabytes into memory per file, which on the UI isolate is dropped
    // frames for the whole scan.
    final tags = await readTagsOffThread(file.path);
    final stat = await file.stat();
    final extension = p.extension(file.path).replaceFirst('.', '').toLowerCase();
    final duration = tags.duration ?? await _probeDuration(file, tags);
    final fallbackTitle = p.basenameWithoutExtension(file.path);
    final artworkPath = await _writeArtwork(file, tags);
    await database.upsertSong(SongDraft(
      path: file.path,
      title: _cleanTitle(tags.title) ?? fallbackTitle,
      artist: tags.artist,
      albumArtist: tags.albumArtist ?? tags.artist,
      album: tags.album,
      genre: tags.genre,
      year: tags.year,
      trackNumber: tags.trackNumber,
      discNumber: tags.discNumber,
      duration: duration,
      sizeBytes: stat.size,
      bitrate: tags.bitrate ?? _estimateBitrate(tags, duration, stat.size),
      sampleRate: tags.sampleRate,
      channels: tags.channels,
      format: extension,
      artworkPath: artworkPath,
      replayGainTrack: tags.replayGainTrack,
      replayGainAlbum: tags.replayGainAlbum,
    ));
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
      await out.writeAsBytes(fitted, flush: true);
    }
    return out.path;
  }

  /// The folder cover for [directory], listed at most once per scan.
  String? _folderCover(Directory directory) {
    final key = p.normalize(directory.path);
    if (_folderCovers.containsKey(key)) return _folderCovers[key];
    return _folderCovers[key] = _folderArtworkFinder(directory);
  }

  /// The artwork cache this scan reads and writes, or null when the host has
  /// no path_provider (plain unit tests), in which case folder covers are used
  /// and pruning is skipped.
  ///
  /// Injected by tests; otherwise the app support directory, which is the same
  /// place `artworkPath` pointed at before the cache became content-keyed.
  Future<Directory?> _artworkDirectoryForScan() async {
    if (_artworkDirectory != null) return _artworkDirectory;
    try {
      final support = await getApplicationSupportDirectory();
      return Directory(p.join(support.path, 'artwork'));
    } catch (_) {
      return null;
    }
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
