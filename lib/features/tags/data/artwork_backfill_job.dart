import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/artwork_cache.dart';
import '../../library/data/library_providers.dart';
import '../../lyrics/data/lyrics_providers.dart' show httpClientProvider;
import '../../player/data/playback_channel.dart';
import '../../player/data/player_controller.dart';
import 'metadata_backfill.dart';
import 'metadata_providers.dart';

const int _maxBackfillArtworkBytes = 10 * 1024 * 1024;

bool _looksLikeImage(List<int> bytes, String? contentType) {
  if (contentType != null &&
      contentType.toLowerCase().trim().startsWith('image/')) {
    return true;
  }
  if (bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF) {
    return true; // JPEG
  }
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true; // PNG
  }
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true; // WebP
  }
  return false;
}

/// The production resolver: search the enabled metadata providers for the
/// album's first song, download the best cover and cache it in app storage.
final artworkBackfillProvider = Provider<MetadataBackfill>((ref) {
  final database = ref.watch(databaseProvider);
  final service = ref.watch(metadataServiceProvider);
  final client = ref.watch(httpClientProvider);
  return MetadataBackfill(
    database: database,
    resolveArtwork: (album) async {
      if (album.songIds.isEmpty) return null;
      final song = await database.song(album.songIds.first);
      if (song == null) return null;
      final candidates = await service.search(song);
      for (final candidate in candidates) {
        final url = await MetadataService.artworkFor(candidate, client);
        if (url == null || url.isEmpty) continue;
        try {
          final response = await client
              .get(Uri.parse(url))
              .timeout(const Duration(seconds: 12));
          final bytes = response.bodyBytes;
          if (response.statusCode != 200 ||
              bytes.isEmpty ||
              bytes.length > _maxBackfillArtworkBytes) {
            continue;
          }
          final contentType = response.headers['content-type'];
          if (!_looksLikeImage(bytes, contentType)) {
            continue;
          }
          final support = await getApplicationSupportDirectory();
          final folder = Directory(p.join(support.path, 'artwork'));
          await folder.create(recursive: true);
          final name = artworkCacheFileName(bytes, mime: contentType);
          final file = File(p.join(folder.path, name));
          if (!await file.exists()) {
            final fitted = await fitArtworkForCache(bytes, mime: contentType);
            final temp = File('${file.path}.tmp');
            try {
              await temp.writeAsBytes(fitted, flush: true);
              await temp.rename(file.path);
            } catch (_) {
              if (await temp.exists()) await temp.delete();
              rethrow;
            }
          }
          return file.path;
        } catch (_) {
          continue;
        }
      }
      return null;
    },
  );
});

/// Runs the backfill after a scan that changed the library, when the setting
/// is on (G44). Listening to the scan here keeps the trigger out of the
/// scanner, so a plain folder walk never waits for the network.
final artworkBackfillSchedulerProvider = Provider<void>((ref) {
  ref.listen(scanControllerProvider, (previous, next) {
    final finished = previous?.running == true && !next.running;
    if (!finished || next.lastResult?.changed != true) return;
    final mode = ref.read(settingsProvider).metadataDownloadMode;
    if (mode == MetadataDownloadMode.never) return;
    unawaited(() async {
      try {
        // "Only Wi-Fi" is a real mode in Oto, not the same as Always: a mobile
        // connection skips the download and the next scan retries.
        if (mode == MetadataDownloadMode.onlyWifi &&
            !await PlaybackChannel.instance.isWifiConnected()) {
          return;
        }
        final filled =
            await ref.read(artworkBackfillProvider).fillMissingArtwork();
        if (filled > 0) {
          ref.read(libraryRevisionProvider.notifier).state++;
        }
      } catch (_) {
        // Offline or no provider answered: try again after the next scan.
      }
    }());
  });
});
