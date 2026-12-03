import 'dart:io';
import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:drift/drift.dart' show Variable;

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';

/// Reads and writes M3U/M3U8 playlists, mapping file paths to library songs.
///
/// Oto Music (G7) imports and exports M3U/M3U8 playlists. Sayuri's existing
/// backup is a full-library JSON; this closes the gap for portable playlist
/// exchange with other players.
///
/// Paths in the M3U are matched to library songs by their `file_path`. Songs
/// not in the library are skipped on import (the playlist is not a library
/// scan). On export, the file path is written relative to the playlist's
/// declared base path when possible, otherwise absolute.

class PlaylistImportExport {
  /// Reads an M3U/M3U8 file and returns the list of paths referenced in it.
  ///
  /// Supports both plain M3U (`EXTINF` optional) and extended M3U8 with UTF-8
  /// encoding. Relative paths are resolved against [baseDir] when present.
  static Future<List<String>> readPaths(String path, {String? baseDir}) async {
    final file = File(path);
    if (!await file.exists()) return const [];
    final text = await file.readAsString();
    final lines = LineSplitter.split(text);
    final out = <String>[];
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      // A non-comment, non-empty line is either a path or a URI.
      final candidate = line.startsWith('file://')
          ? line.substring(7)
          : line;
      final resolved = baseDir != null && !candidate.startsWith('/')
          ? p.normalize(p.join(baseDir, candidate))
          : candidate;
      if (resolved.isNotEmpty) out.add(resolved);
    }
    return out.toSet().toList();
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

  /// Writes a playlist to an M3U8 file.
  ///
  /// [songs] are the library songs to include. [basePath] is the directory
  /// against which paths are made relative when writing; pass `null` to write
  /// absolute paths.
  static Future<void> writeM3u8(
    String path,
    List<Song> songs, {
    String? basePath,
  }) async {
    final file = File(path);
    await file.parent.create(recursive: true);
    final buffer = StringBuffer();
    buffer.writeln('#EXTM3U');
    for (final song in songs) {
      final title = _escapeM3u(song.title);
      final artist = _escapeM3u(song.artist ?? 'Unknown artist');
      buffer.writeln('#EXTINF:-1,$title - $artist');
      buffer.writeln(_pathForExport(song.path, basePath));
    }
    await file.writeAsString(buffer.toString(), flush: true);
  }

  /// Exports a single playlist by ID to an M3U8 file.
  static Future<void> exportPlaylist(
    SayuriDatabase db,
    int playlistId,
    String destination, {
    String? basePath,
  }) async {
    final songs = await db.playlistSongs(playlistId);
    await writeM3u8(destination, songs, basePath: basePath);
  }

  /// Imports paths from an M3U/M3U8 file as a new playlist.
  ///
  /// [playlistName] is the name of the playlist to create. Paths are matched to
  /// library songs; songs not found in the library are skipped. Returns the ID
  /// of the created playlist and the number of songs added.
  static Future<(int id, int added)> importM3u8(
    SayuriDatabase db,
    String source,
    String playlistName, {
    String? baseDir,
  }) async {
    final paths = await readPaths(source, baseDir: baseDir);
    final songIds = <int>[];
    for (final path in paths) {
      final id = await _findSongId(db, path);
      if (id != null) songIds.add(id);
    }
    if (songIds.isEmpty) {
      // Create an empty playlist even when nothing matched, so the user sees
      // the result instead of a no-op.
      final id = await db.createPlaylist(playlistName);
      return (id, 0);
    }
    final id = await db.createPlaylist(playlistName);
    await db.addToPlaylist(id, songIds);
    return (id, songIds.length);
  }

  /// Finds a library song by path, or `null` when the song is not in the library.
  static Future<int?> _findSongId(SayuriDatabase db, String path) async {
    final normalized = p.normalize(path);
    final rows = await db.songs(
      where: 'file_path = ?',
      variables: [Variable.withString(normalized)],
    );
    if (rows.isEmpty) return null;
    return rows.first.id;
  }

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
