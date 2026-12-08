import 'dart:async';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';

/// Fills in missing album artwork from an injected resolver (G44).
///
/// The resolver returns a real file path for an album's cover (or null when the
/// providers have nothing), and the job writes it onto every song of that
/// album, so a library scanned from a folder without embedded art still gets a
/// cover without a manual lookup per track.
class MetadataBackfill {
  const MetadataBackfill({required this.database, required this.resolveArtwork});

  final SayuriDatabase database;
  final Future<String?> Function(Album album) resolveArtwork;

  /// Returns how many albums were filled.
  Future<int> fillMissingArtwork({int limit = 40}) async {
    final albums = await database.albums();
    var filled = 0;
    for (final album in albums) {
      if (filled >= limit) break;
      if ((album.artworkPath ?? '').trim().isNotEmpty) continue;
      String? path;
      try {
        path = await resolveArtwork(album);
      } catch (_) {
        continue;
      }
      if (path == null || path.isEmpty) continue;
      for (final songId in album.songIds) {
        final song = await database.song(songId);
        if (song == null) continue;
        await database.updateSongArtwork(song.path, path);
      }
      filled++;
    }
    return filled;
  }
}
