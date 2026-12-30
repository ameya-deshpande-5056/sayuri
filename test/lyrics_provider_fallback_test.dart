import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/lyrics/data/lyrics_providers.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ControlledProvider implements LyricsProvider {
  _ControlledProvider({
    required this.id,
    required this.label,
    required this.handler,
  });

  @override
  final String id;

  @override
  final String label;

  final Future<Lyrics?> Function(Song song) handler;
  int callCount = 0;

  @override
  Future<Lyrics?> search(Song song) {
    callCount++;
    return handler(song);
  }
}

Future<(ProviderContainer, int)> _setupContainer(
  List<LyricsProvider> providers, {
  String title = 'Midnight City',
  String artist = 'M83',
  Duration duration = const Duration(seconds: 243),
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = SayuriDatabase.memory();
  final songId = await database.upsertSong(
    SongDraft(
      path: '/music/test/$title.flac',
      title: title,
      artist: artist,
      album: 'Hurry Up, We\'re Dreaming',
      duration: duration,
    ),
  );
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      lyricsProvidersProvider.overrideWithValue(providers),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await database.close();
  });
  return (container, songId);
}

void main() {
  group('Individual lyrics providers', () {
    const song = Song(
      id: 1,
      path: '/music/test.flac',
      title: 'Midnight City',
      artist: 'M83',
      album: 'Hurry Up, We\'re Dreaming',
      duration: Duration(seconds: 243),
    );

    test('LrclibProvider parses synced lyrics and falls back to /api/search on 404',
        () async {
      var getCalled = false;
      var searchCalled = false;
      final client = MockClient((request) async {
        if (request.url.path == '/api/get') {
          getCalled = true;
          return http.Response('Not Found', 404);
        }
        if (request.url.path == '/api/search') {
          searchCalled = true;
          return http.Response(
            jsonEncode([
              {
                'trackName': 'Wrong Track',
                'artistName': 'Other Artist',
                'duration': 180,
                'syncedLyrics': '[00:01.00]Wrong song',
              },
              {
                'trackName': 'Midnight City',
                'artistName': 'M83',
                'duration': 243,
                'syncedLyrics': '[00:10.00]Waiting in a car',
              },
            ]),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final lyrics = await LrclibProvider(client).search(song);
      expect(getCalled, isTrue);
      expect(searchCalled, isTrue);
      expect(lyrics, isNotNull);
      expect(lyrics!.isSynced, isTrue);
      expect(lyrics.lines.first.text, 'Waiting in a car');
    });

    test('LrclibProvider throws typed exception on 429 and malformed JSON', () async {
      final rateClient = MockClient(
        (_) async => http.Response('Too Many Requests', 429),
      );
      await expectLater(
        LrclibProvider(rateClient).search(song),
        throwsA(
          isA<LyricsProviderException>()
              .having((e) => e.kind, 'kind', LyricsErrorKind.rateLimited),
        ),
      );

      final badJsonClient = MockClient(
        (_) async => http.Response('["not-an-object"]', 200),
      );
      await expectLater(
        LrclibProvider(badJsonClient).search(song),
        throwsA(
          isA<LyricsProviderException>()
              .having((e) => e.kind, 'kind', LyricsErrorKind.invalidResponse),
        ),
      );
    });

    test('NeteaseProvider validates candidate track and rejects unrelated songs',
        () async {
      final client = MockClient((request) async {
        if (request.url.path.contains('/api/search/get/web')) {
          return http.Response(
            jsonEncode({
              'result': {
                'songs': [
                  {
                    'id': 111,
                    'name': 'Completely Different Song',
                    'artists': [
                      {'name': 'Other'}
                    ],
                    'duration': 120000,
                  },
                  {
                    'id': 222,
                    'name': 'Midnight City',
                    'artists': [
                      {'name': 'M83'}
                    ],
                    'duration': 243000,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.path.contains('/api/song/lyric')) {
          expect(request.url.queryParameters['id'], '222');
          return http.Response(
            jsonEncode({
              'lrc': {'lyric': '[00:12.00]Waiting for a ride in the dark'},
            }),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final lyrics = await NeteaseProvider(client).search(song);
      expect(lyrics, isNotNull);
      expect(lyrics!.isSynced, isTrue);
      expect(lyrics.lines.first.text, 'Waiting for a ride in the dark');
    });

    test('KugouProvider passes milliseconds, validates match, and decodes base64',
        () async {
      final encodedLrc = base64Encode(utf8.encode('[00:05.00]City lights'));
      final client = MockClient((request) async {
        if (request.url.host == 'mobilecdn.kugou.com') {
          return http.Response(
            jsonEncode({
              'data': {
                'info': [
                  {
                    'hash': 'abc123',
                    'songname': 'Midnight City',
                    'singername': 'M83',
                    'duration': 243,
                  },
                ],
              },
            }),
            200,
          );
        }
        if (request.url.host == 'krcs.kugou.com') {
          // Must send duration in milliseconds, not seconds.
          expect(request.url.queryParameters['duration'], '243000');
          return http.Response(
            jsonEncode({
              'candidates': [
                {
                  'id': '99',
                  'accesskey': 'key99',
                  'song': 'Midnight City',
                  'singer': 'M83',
                  'duration': 243000,
                },
              ],
            }),
            200,
          );
        }
        if (request.url.host == 'lyrics.kugou.com') {
          return http.Response(
            jsonEncode({'content': encodedLrc}),
            200,
          );
        }
        return http.Response('Not Found', 404);
      });

      final lyrics = await KugouProvider(client).search(song);
      expect(lyrics, isNotNull);
      expect(lyrics!.isSynced, isTrue);
      expect(lyrics.lines.first.text, 'City lights');
    });

    test('NeteaseProvider and KugouProvider send Referer, Origin and Accept headers',
        () async {
      final neteaseHeaders = <Map<String, String>>[];
      final neteaseClient = MockClient((request) async {
        neteaseHeaders.add(Map<String, String>.from(request.headers));
        return http.Response(jsonEncode({'result': {'songs': []}}), 200);
      });
      await NeteaseProvider(neteaseClient).search(song);
      expect(neteaseHeaders, isNotEmpty);
      expect(neteaseHeaders.first['Referer'], 'https://music.163.com/');
      expect(neteaseHeaders.first['Origin'], 'https://music.163.com');
      expect(neteaseHeaders.first['Accept'], 'application/json');

      final kugouHeaders = <Map<String, String>>[];
      final kugouClient = MockClient((request) async {
        kugouHeaders.add(Map<String, String>.from(request.headers));
        return http.Response(jsonEncode({'data': {'info': []}}), 200);
      });
      await KugouProvider(kugouClient).search(song);
      expect(kugouHeaders, isNotEmpty);
      expect(kugouHeaders.first['Referer'], 'https://www.kugou.com/');
      expect(kugouHeaders.first['Origin'], 'https://www.kugou.com');
      expect(kugouHeaders.first['Accept'], 'application/json');
    });
  });

  group('Multi-provider fallback pipeline', () {
    test('LRCLIB succeeds without calling NetEase or Kugou', () async {
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) async => const Lyrics(plain: 'From LRCLIB'),
      );
      final netease = _ControlledProvider(
        id: 'netease',
        label: 'NetEase',
        handler: (_) async => const Lyrics(plain: 'From NetEase'),
      );
      final kugou = _ControlledProvider(
        id: 'kugou',
        label: 'Kugou',
        handler: (_) async => const Lyrics(plain: 'From Kugou'),
      );

      final (container, songId) = await _setupContainer([lrclib, netease, kugou]);
      final res = await container.read(songLyricsProvider(songId).future);
      expect(res.provider, 'LRCLIB');
      expect(res.lyrics.plain, 'From LRCLIB');
      expect(lrclib.callCount, 1);
      expect(netease.callCount, 0);
      expect(kugou.callCount, 0);
    });

    test('NetEase succeeds when LRCLIB returns null, times out, or returns malformed data',
        () async {
      for (final lrclibHandler in <Future<Lyrics?> Function(Song)>[
        (_) async => null,
        (_) async => throw TimeoutException('LRCLIB timed out'),
        (_) async => throw const LyricsProviderException(
              LyricsErrorKind.invalidResponse,
              'bad json',
            ),
      ]) {
        final lrclib = _ControlledProvider(
          id: 'lrclib',
          label: 'LRCLIB',
          handler: lrclibHandler,
        );
        final netease = _ControlledProvider(
          id: 'netease',
          label: 'NetEase',
          handler: (_) async => const Lyrics(plain: 'NetEase rescued'),
        );
        final kugou = _ControlledProvider(
          id: 'kugou',
          label: 'Kugou',
          handler: (_) async => const Lyrics(plain: 'Kugou'),
        );

        final (container, songId) =
            await _setupContainer([lrclib, netease, kugou]);
        final res = await container.read(songLyricsProvider(songId).future);
        expect(res.provider, 'NetEase');
        expect(res.lyrics.plain, 'NetEase rescued');
        expect(kugou.callCount, 0);
      }
    });

    test('Kugou succeeds after LRCLIB and NetEase both fail', () async {
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) async => throw TimeoutException('timeout'),
      );
      final netease = _ControlledProvider(
        id: 'netease',
        label: 'NetEase',
        handler: (_) async =>
            throw const SocketException('Connection reset by peer'),
      );
      final kugou = _ControlledProvider(
        id: 'kugou',
        label: 'Kugou',
        handler: (_) async => const Lyrics(plain: 'Kugou rescued'),
      );

      final (container, songId) = await _setupContainer([lrclib, netease, kugou]);
      final res = await container.read(songLyricsProvider(songId).future);
      expect(res.provider, 'Kugou');
      expect(res.lyrics.plain, 'Kugou rescued');
    });

    test('All providers fail reports final network error cleanly', () async {
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) async => throw TimeoutException('timeout'),
      );
      final netease = _ControlledProvider(
        id: 'netease',
        label: 'NetEase',
        handler: (_) async => throw const SocketException('No route to host'),
      );
      final kugou = _ControlledProvider(
        id: 'kugou',
        label: 'Kugou',
        handler: (_) async => throw const SocketException('Network down'),
      );

      final (container, songId) = await _setupContainer([lrclib, netease, kugou]);
      final res = await container.read(songLyricsProvider(songId).future);
      expect(res.lyrics.isEmpty, isTrue);
      expect(res.provider, 'none');
      expect(
        res.error,
        'Network unavailable. Check your internet connection and try again.',
      );
      expect(res.attemptedProviders, ['LRCLIB', 'NetEase', 'Kugou']);
      expect(res.providerErrors.keys, containsAll(['LRCLIB', 'NetEase', 'Kugou']));
      expect(res.hasProviderErrors, isTrue);
    });

    test('Fallback failures are recorded when an earlier provider returns null',
        () async {
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) async => null,
      );
      final netease = _ControlledProvider(
        id: 'netease',
        label: 'NetEase',
        handler: (_) async => throw const LyricsProviderException(
          LyricsErrorKind.auth,
          'HTTP 403',
        ),
      );
      final kugou = _ControlledProvider(
        id: 'kugou',
        label: 'Kugou',
        handler: (_) async => throw TimeoutException('timeout'),
      );

      final (container, songId) = await _setupContainer([lrclib, netease, kugou]);
      final res = await container.read(songLyricsProvider(songId).future);
      expect(res.lyrics.isEmpty, isTrue);
      expect(res.error, 'No lyrics found for this track.');
      expect(res.attemptedProviders, ['LRCLIB', 'NetEase', 'Kugou']);
      expect(res.providerErrors.keys, ['NetEase', 'Kugou']);
      expect(
        res.providerErrors['NetEase'],
        'Lyrics service rejected the request due to authorization.',
      );
      expect(
        res.providerErrors['Kugou'],
        'Lyrics request timed out. Please try again.',
      );
      expect(res.providerErrorSummary, contains('NetEase:'));
      expect(res.providerErrorSummary, contains('Kugou:'));
    });

    test('Deduplicates concurrent requests and preserves valid cache against later failures',
        () async {
      var shouldFail = false;
      final completer = Completer<Lyrics?>();
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) async {
          if (shouldFail) throw const SocketException('Offline');
          return completer.future;
        },
      );

      final (container, songId) = await _setupContainer([lrclib]);
      final cache = container.read(lyricsCacheProvider);
      const song = Song(
        id: 1,
        path: '/music/test/Midnight City.flac',
        title: 'Midnight City',
        artist: 'M83',
        album: 'Hurry Up, We\'re Dreaming',
        duration: Duration(seconds: 243),
      );

      // Two concurrent resolves share a single in-flight request.
      final f1 = cache.resolve(song, [lrclib]);
      final f2 = cache.resolve(song, [lrclib]);
      completer.complete(const Lyrics(plain: 'Cached line'));
      final r1 = await f1;
      final r2 = await f2;
      expect(lrclib.callCount, 1);
      expect(r1.lyrics.plain, 'Cached line');
      expect(r2.lyrics.plain, 'Cached line');

      // Subsequent lookup while offline returns valid cached lyrics and never overwrites them.
      shouldFail = true;
      final r3 = await cache.resolve(song, [lrclib]);
      expect(r3.lyrics.plain, 'Cached line');
      expect(r3.provider, 'LRCLIB');

      // Calling putIfValid with empty/error result does not clobber cache.
      cache.putIfValid(
        LyricsCache.keyFor(song),
        const LyricsResult(lyrics: Lyrics(), provider: 'none', error: 'fail'),
      );
      expect(cache.get(LyricsCache.keyFor(song))?.lyrics.plain, 'Cached line');
      expect(songId, isPositive);
    });

    test('Disposing/cancelling during retrieval discards stale updates', () async {
      final gate = Completer<Lyrics?>();
      final lrclib = _ControlledProvider(
        id: 'lrclib',
        label: 'LRCLIB',
        handler: (_) => gate.future,
      );
      final (container, songId) = await _setupContainer([lrclib]);
      final cache = container.read(lyricsCacheProvider);
      const song = Song(
        id: 99,
        path: '/music/test/Stale.flac',
        title: 'Stale',
        artist: 'Artist',
        duration: Duration(seconds: 200),
      );
      var cancelled = false;
      final future = cache.resolve(
        song,
        [lrclib],
        isCancelled: () => cancelled,
      );
      // User changes track before provider completes.
      cancelled = true;
      gate.complete(const Lyrics(plain: 'Stale lyrics'));
      final res = await future;
      expect(res.lyrics.isEmpty, isTrue);
      expect(cache.get(LyricsCache.keyFor(song)), isNull);
      expect(songId, isPositive);
    });

    test('lyricsProvidersProvider respects settings order and enabled subset',
        () async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = SayuriDatabase.memory();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          databaseProvider.overrideWithValue(database),
        ],
      );
      addTearDown(() async {
        container.dispose();
        await database.close();
      });

      expect(
        container.read(lyricsProvidersProvider).map((p) => p.id).toList(),
        ['lrclib', 'netease', 'kugou'],
      );

      container.read(settingsProvider.notifier).update(
            (s) => s.copyWith(lyricsProviders: ['kugou', 'netease']),
          );
      expect(
        container.read(lyricsProvidersProvider).map((p) => p.id).toList(),
        ['kugou', 'netease'],
      );
    });
  });
}
