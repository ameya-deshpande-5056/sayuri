import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/library_providers.dart';
import '../../lyrics/data/lyrics_providers.dart' show httpClientProvider;
import '../../player/data/playback_channel.dart';
import '../../player/data/player_controller.dart';
import 'metadata_backfill.dart';
import 'metadata_providers.dart';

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
          if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
            continue;
          }
          final support = await getApplicationSupportDirectory();
          final folder = Directory(p.join(support.path, 'artwork'));
          await folder.create(recursive: true);
          final name = 'backfill-${album.name.hashCode}-'
              '${album.artist.hashCode}.jpg';
          final file = File(p.join(folder.path, name));
          await file.writeAsBytes(response.bodyBytes, flush: true);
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
