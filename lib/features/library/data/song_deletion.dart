import 'dart:io';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../player/data/playback_channel.dart';

/// What a delete-from-device run did (G34).
class DeletionReport {
  const DeletionReport({required this.deleted, required this.failed});

  final int deleted;
  final List<({Song song, String error})> failed;

  bool get hasFailures => failed.isNotEmpty;
}

/// Deletes the audio files behind songs and drops them from the library.
///
/// On Android the file usually lives outside the app's own storage, so the
/// native side answers `deleteMediaFile` with a MediaStore delete (asking for
/// the system write consent when scoped storage requires it). Everywhere else,
/// and when the platform channel is absent, the file is deleted directly.
class SongDeletionService {
  SongDeletionService(this._db, {Future<bool> Function(Song song)? deleteFile})
      : _deleteFile = deleteFile;

  final SayuriDatabase _db;
  final Future<bool> Function(Song song)? _deleteFile;

  Future<DeletionReport> deleteSongs(List<Song> songs) async {
    if (songs.isEmpty) {
      return const DeletionReport(deleted: 0, failed: []);
    }
    final deletedIds = <int>[];
    final failed = <({Song song, String error})>[];
    if (_deleteFile == null && songs.length > 1) {
      final batch = await PlaybackChannel.instance.deleteMediaFiles(
        [for (final s in songs) s.path],
      );
      if (batch != null && batch.length == songs.length) {
        for (var i = 0; i < songs.length; i++) {
          if (batch[i]) {
            deletedIds.add(songs[i].id);
          } else {
            failed.add((song: songs[i], error: 'The file could not be deleted.'));
          }
        }
        if (deletedIds.isNotEmpty) await _db.removeSongs(deletedIds);
        return DeletionReport(deleted: deletedIds.length, failed: failed);
      }
    }
    for (final song in songs) {
      try {
        final removed = await (_deleteFile ?? _deleteFromDevice)(song);
        if (!removed) {
          failed.add((song: song, error: 'The file could not be deleted.'));
          continue;
        }
        deletedIds.add(song.id);
      } catch (error) {
        failed.add((song: song, error: '$error'));
      }
    }
    if (deletedIds.isNotEmpty) await _db.removeSongs(deletedIds);
    return DeletionReport(deleted: deletedIds.length, failed: failed);
  }

  static Future<bool> _deleteFromDevice(Song song) async {
    final handled = await PlaybackChannel.instance.deleteMediaFile(song.path);
    // `false` is a refused MediaStore consent: falling back to a direct delete
    // here would bypass the system prompt. Only `null` (no native handler) may
    // delete the file ourselves.
    if (handled != null) return handled;
    final file = File(song.path);
    if (!file.existsSync()) return true;
    file.deleteSync();
    return true;
  }
}
