import 'dart:io';
import 'dart:convert';

import 'package:path/path.dart' as p;

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';

/// Reads and writes M3U/M3U8 and PLS playlists, mapping file paths to library
/// songs.
///
/// Oto Music (G7) imports and exports M3U/M3U8 as well as PLS. Sayuri's
/// existing backup is a full-library JSON; this closes the gap for portable
/// playlist exchange with other players.
///
/// Paths in the playlist are matched to library songs by their `file_path`.
/// Songs not in the library are skipped on import (the playlist is not a
/// library scan). On export, the file path is written relative to the
/// playlist's declared base path when possible, otherwise absolute.

enum PlaylistFormat { m3u8, pls }

class PlaylistImportExport {
  /// Picks the format from a file name; anything that is not `.pls` is
  /// treated as M3U/M3U8, which is the more common format.
  static PlaylistFormat formatFor(String path) =>
      p.extension(path).toLowerCase() == '.pls'
          ? PlaylistFormat.pls
          : PlaylistFormat.m3u8;

  /// Reads an M3U/M3U8 or PLS file and returns the list of paths referenced.
  ///
  /// Supports plain M3U, extended M3U8 (UTF-8 `EXTINF`) and PLS (`FileN=`
  /// entries). Relative paths are resolved against [baseDir] when present.
  static Future<List<String>> readPaths(String path, {String? baseDir}) async {
    final file = File(path);
    if (!await file.exists()) return const [];
    final text = await file.readAsString();
    return readPathsFromText(
      text,
      format: formatFor(path),
      baseDir: baseDir,
    );
  }

  /// Parses playlist text, exposed separately so tests and callers that
  /// already hold the bytes can avoid touching the disk.
  static List<String> readPathsFromText(
    String text, {
    required PlaylistFormat format,
    String? baseDir,
  }) {
    final entries =
        format == PlaylistFormat.pls ? _plsEntries(text) : _m3uEntries(text);
    final out = <String>[];
    for (final candidate in entries) {
      final resolved = baseDir != null && !p.isAbsolute(candidate)
          ? p.normalize(p.join(baseDir, candidate))
          : candidate;
      if (resolved.isNotEmpty) out.add(resolved);
    }
    return out.toSet().toList();
  }

  static List<String> _m3uEntries(String text) {
    final out = <String>[];
    for (final raw in LineSplitter.split(text)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final candidate = _decodeFileEntry(line);
      if (candidate.isNotEmpty) out.add(candidate);
    }
    return out;
  }

  static String _decodeFileEntry(String line) {
    if (!line.startsWith('file://')) return line;
    try {
      final uri = Uri.tryParse(line);
      if (uri != null && uri.scheme == 'file') {
        return uri.toFilePath();
      }
    } catch (_) {
      // Fall back to direct percent-decoding for non-strict file:// entries.
    }
    try {
      return Uri.decodeFull(line.substring(7));
    } catch (_) {
      return line.substring(7);
    }
  }

  static List<String> _plsEntries(String text) {
    final indexed = <int, String>{};
    final unnumbered = <String>[];
    for (final raw in LineSplitter.split(text)) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith(';') || line.startsWith('[')) {
        continue;
      }
      final split = line.indexOf('=');
      if (split <= 0) continue;
      final key = line.substring(0, split).trim().toLowerCase();
      final value = line.substring(split + 1).trim();
      if (value.isEmpty) continue;
      if (!key.startsWith('file')) continue;
      final index = int.tryParse(key.substring(4));
      if (index == null) {
        unnumbered.add(value);
      } else {
        indexed[index] = value;
      }
    }
    final keys = indexed.keys.toList()..sort();
    return [for (final key in keys) indexed[key]!, ...unnumbered];
  }

  /// Builds an M3U8 document for the provided songs.
  static String buildM3u8(List<Song> songs, {String? basePath}) {
    final buffer = StringBuffer('#EXTM3U\n');
    for (final song in songs) {
      final title = _escapeM3u(song.title);
      final artist = _escapeM3u(song.artist ?? 'Unknown artist');
      buffer.writeln('#EXTINF:-1,$title - $artist');
      buffer.writeln(_pathForExport(song.path, basePath));
    }
    return buffer.toString();
  }

  /// Builds a PLS document for the provided songs.
  ///
  /// PLS keeps the title in its own `TitleN` key, so the file name is used as
  /// the display title when the tag is empty.
  static String buildPls(List<Song> songs, {String? basePath}) {
    final buffer = StringBuffer('[playlist]\n');
    var index = 0;
    for (final song in songs) {
      index++;
      final title = song.title.trim().isEmpty
          ? p.basenameWithoutExtension(song.path)
          : song.title;
      buffer.writeln('File$index=${_pathForExport(song.path, basePath)}');
      buffer.writeln('Title$index=${title.replaceAll(RegExp(r'[\r\n]'), ' ')}');
      buffer.writeln(
        'Length$index=${song.duration > Duration.zero ? (song.duration.inMilliseconds / 1000).round() : -1}',
      );
    }
    buffer.writeln('NumberOfEntries=$index');
    buffer.writeln('Version=2');
    return buffer.toString();
  }

  /// Writes a playlist to an M3U8 file.
  static Future<void> writeM3u8(
    String path,
    List<Song> songs, {
    String? basePath,
  }) async {
    await _write(path, buildM3u8(songs, basePath: basePath));
  }

  /// Writes a playlist to a PLS file.
  static Future<void> writePls(
    String path,
    List<Song> songs, {
    String? basePath,
  }) async {
    await _write(path, buildPls(songs, basePath: basePath));
  }

  static Future<void> _write(String path, String text) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsString(text, flush: true);
  }

  /// Exports a single playlist by ID, choosing the format from the destination
  /// extension (`.pls` → PLS, everything else → M3U8).
  static Future<void> exportPlaylist(
    SayuriDatabase db,
    int playlistId,
    String destination, {
    String? basePath,
  }) async {
    final songs = await db.playlistSongs(playlistId);
    switch (formatFor(destination)) {
      case PlaylistFormat.pls:
        await writePls(destination, songs, basePath: basePath);
      case PlaylistFormat.m3u8:
        await writeM3u8(destination, songs, basePath: basePath);
    }
  }

  /// Imports a playlist file as a new playlist.
  ///
  /// [playlistName] is the name of the playlist to create. Paths are matched to
  /// library songs; songs not found in the library are skipped. Returns the ID
  /// of the created playlist and the number of songs added.
  static Future<(int id, int added)> importPlaylist(
    SayuriDatabase db,
    String source,
    String playlistName, {
    String? baseDir,
  }) async {
    final paths = await readPaths(source, baseDir: baseDir);
    final known = await db.songIdsAndPaths();
    final idByPath = <String, int>{
      for (final entry in known) p.normalize(entry.path): entry.id,
    };
    final songIds = <int>[];
    for (final path in paths) {
      final id = idByPath[p.normalize(path)];
      if (id != null) songIds.add(id);
    }
    // Create the playlist even when nothing matched, so the user sees the
    // result instead of a no-op.
    final id = await db.createPlaylist(playlistName);
    if (songIds.isNotEmpty) await db.addToPlaylist(id, songIds);
    return (id, songIds.length);
  }

  /// Imports paths from an M3U/M3U8 file as a new playlist.
  static Future<(int id, int added)> importM3u8(
    SayuriDatabase db,
    String source,
    String playlistName, {
    String? baseDir,
  }) =>
      importPlaylist(db, source, playlistName, baseDir: baseDir);

  /// Makes [path] relative to [basePath] when possible, otherwise returns it
  /// absolute.
  static String _pathForExport(String path, String? basePath) {
    if (basePath == null) return path;
    final base = p.normalize(basePath);
    if (path.startsWith(base)) {
      final rel = path.substring(base.length);
      // Strip a leading separator that `substring` may have produced.
      return rel.startsWith('/') ? rel.substring(1) : rel;
    }
    return path;
  }

  /// Escapes a string for safe inclusion in an M3U `EXTINF` info field.
  static String _escapeM3u(String raw) {
    // M3U info fields use comma as the delimiter between duration and title.
    // Replace commas to avoid breaking the format.
    return raw.replaceAll(',', ';');
  }
}
