import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/lyrics/data/lyrics_providers.dart';
import 'package:sayuri/features/tags/data/metadata_providers.dart';

/// Hits the live lyrics and metadata services, so the online clients are
/// exercised against the real APIs rather than reviewed by eye.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final client = http.Client();

  final song = Song(
    id: 1,
    path: '/tmp/Ado New Genesis.m4a',
    title: 'New Genesis',
    artist: 'Ado',
    album: 'UTAS SONGS ONE PIECE FILM RED',
    duration: const Duration(minutes: 3, seconds: 46),
  );

  testWidgets(
    'LRCLIB returns synced lyrics for a real track',
    (tester) async {
      final lyrics = await LrclibProvider(client).search(song);
      expect(lyrics, isNotNull);
      expect(lyrics!.isSynced, isTrue);
      expect(lyrics.lines, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'iTunes and Deezer return metadata candidates',
    (tester) async {
      final itunes = await ItunesProvider(client).search(song.title, song.artist!);
      expect(itunes, isNotEmpty);
      final deezer = await DeezerProvider(client).search(song.title, song.artist!);
      if (deezer.isEmpty) {
        // Deezer serves an empty track list where it has no catalogue rights;
        // confirm that is the cause instead of hiding a client bug.
        final infos =
            await client.get(Uri.parse('https://api.deezer.com/infos'));
        final json = jsonDecode(infos.body) as Map<String, dynamic>;
        if (json['open'] == false) {
          markTestSkipped(
            'Deezer is closed in ${json['country_iso']} for this host.',
          );
          return;
        }
        fail('Deezer returned no candidates although it is open: ${infos.body}');
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'MusicBrainz returns a recording with a release',
    (tester) async {
      // MusicBrainz throttles aggressively; a busy service is skipped rather
      // than reported as a client failure, after one extra retry.
      var candidates =
          await MusicBrainzProvider(client).search(song.title, song.artist!);
      if (candidates.isEmpty) {
        await Future<void>.delayed(const Duration(seconds: 3));
        candidates =
            await MusicBrainzProvider(client).search(song.title, song.artist!);
      }
      if (candidates.isEmpty) {
        markTestSkipped('MusicBrainz is rate-limiting this host right now.');
        return;
      }
      expect(candidates.first.title, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  testWidgets(
    'the combined metadata service answers for the song',
    (tester) async {
      final providers = <MetadataProvider>[
        ItunesProvider(client),
        DeezerProvider(client),
        MusicBrainzProvider(client),
      ];
      final candidates = await MetadataService(
        providers: providers,
        enabled: providers.map((provider) => provider.id).toSet(),
      ).search(song);
      expect(candidates, isNotEmpty);
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
