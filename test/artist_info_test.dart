import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sayuri/features/tags/data/metadata_providers.dart';

class _FakeProvider implements ArtistMetadataProvider {
  _FakeProvider({
    this.name = 'Fake',
    this.bio,
    this.imageUrl,
    this.fails = false,
    this.onCall,
  });

  final String name;
  final String? bio;
  final String? imageUrl;
  final bool fails;
  final void Function()? onCall;

  @override
  String get id => 'fake_$name';

  @override
  String get label => name;

  @override
  Future<List<ArtistMetadataCandidate>> searchByName(String query) async {
    onCall?.call();
    if (fails) throw StateError('provider down');
    return [
      ArtistMetadataCandidate(
        source: name,
        name: query,
        bio: bio,
        imageUrl: imageUrl,
      ),
    ];
  }
}

void main() {
  group('artist info merge (G10)', () {
    test('takes the portrait from one provider and the prose from another', () {
      final info = mergeArtistInfo(const [
        ArtistMetadataCandidate(
          source: 'Last.fm',
          name: 'Aurora',
          bio: 'Aurora Aksnes is a Norwegian singer.',
        ),
        ArtistMetadataCandidate(
          source: 'iTunes',
          name: 'Aurora',
          imageUrl: 'https://img/600.jpg',
        ),
      ]);
      expect(info.imageUrl, 'https://img/600.jpg');
      expect(info.imageSource, 'iTunes');
      expect(info.bio, 'Aurora Aksnes is a Norwegian singer.');
      expect(info.bioSource, 'Last.fm');
      expect(info.isComplete, isTrue);
    });

    test('ignores blank values so the next result can fill them', () {
      final info = mergeArtistInfo(const [
        ArtistMetadataCandidate(
          source: 'A',
          name: 'X',
          imageUrl: '   ',
          bio: '',
        ),
        ArtistMetadataCandidate(
          source: 'B',
          name: 'X',
          imageUrl: 'https://img/b.jpg',
          bio: 'Real biography.',
        ),
      ]);
      expect(info.imageUrl, 'https://img/b.jpg');
      expect(info.imageSource, 'B');
      expect(info.bio, 'Real biography.');
      expect(info.bioSource, 'B');
    });

    test('no candidates is empty, not a half-filled result', () {
      expect(mergeArtistInfo(const []).isEmpty, isTrue);
      expect(mergeArtistInfo(const []).isComplete, isFalse);
    });
  });

  group('Last.fm artist provider', () {
    test('a blank API key makes no request', () async {
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response('{}', 200);
      });
      expect(await LastFmArtistProvider(client, '  ').searchByName('Aurora'),
          isEmpty);
      expect(requests, 0);
    });

    test('reads the biography from content, not the publish date', () async {
      final client = MockClient((request) async {
        expect(request.url.queryParameters['method'], 'artist.getInfo');
        return http.Response(
          jsonEncode({
            'artist': {
              'name': 'Aurora',
              'image': [
                {'#text': 'https://lastfm/small.png', 'size': 'small'},
                {'#text': 'https://lastfm/large.png', 'size': 'extralarge'},
              ],
              'bio': {
                'published': '01 Jan 2020, 00:00',
                'summary': '<a href="https://last.fm">Read more on Last.fm</a>',
                'content': 'Aurora Aksnes is a Norwegian singer &amp; '
                    'songwriter. <a href="https://last.fm">'
                    'Read more on Last.fm</a>',
              },
            },
          }),
          200,
        );
      });

      final candidate =
          (await LastFmArtistProvider(client, 'key').searchByName('Aurora'))
              .single;
      expect(candidate.bio, 'Aurora Aksnes is a Norwegian singer & songwriter.');
      expect(candidate.imageUrl, 'https://lastfm/large.png');
    });

    test('a biography without a picture leaves the image empty', () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'artist': {
                'name': 'Nobody',
                // Last.fm's shared placeholder star.
                'image': [
                  {
                    '#text':
                        'https://lastfm.freetls.fastly.net/i/u/300x300/2a96cbd8b46e442fc41c2b86b821562f.png',
                  },
                ],
                'bio': {'content': 'An artist without a portrait.'},
              },
            }),
            200,
          ));

      final candidate =
          (await LastFmArtistProvider(client, 'key').searchByName('Nobody'))
              .single;
      expect(candidate.imageUrl, isNull);
      expect(candidate.bio, 'An artist without a portrait.');
    });
  });

  group('iTunes artist provider (no key)', () {
    test('uses the matching album cover as the portrait', () async {
      final client = MockClient((request) async {
        final entity = request.url.queryParameters['entity'];
        if (entity == 'musicArtist') {
          return http.Response(
            jsonEncode({
              'results': [
                {'artistName': 'Aurora', 'primaryGenreName': 'Pop'},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'results': [
              {
                'artistName': 'Aurora Tribute Band',
                'artworkUrl100': 'https://img/wrong/100x100bb.jpg',
              },
              {
                'artistName': 'Aurora',
                'artworkUrl100': 'https://img/right/100x100bb.jpg',
              },
            ],
          }),
          200,
        );
      });

      final candidate =
          (await ItunesArtistProvider(client).searchByName('Aurora')).single;
      expect(candidate.imageUrl, 'https://img/right/600x600bb.jpg');
      expect(candidate.bio, isNull);
    });

    test('returns nothing when no result carries that exact artist name',
        () async {
      final client = MockClient((_) async => http.Response(
            jsonEncode({
              'results': [
                {'artistName': 'Aurora Cover Crew'},
              ],
            }),
            200,
          ));
      expect(await ItunesArtistProvider(client).searchByName('Aurora'),
          isEmpty);
    });
  });

  group('Wikipedia artist provider (no key)', () {
    test('returns the band summary for the searched article', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/w/api.php') {
          return http.Response(
            jsonEncode({
              'query': {
                'search': [
                  {'title': 'Aurora (singer)'},
                ],
              },
            }),
            200,
          );
        }
        expect(request.url.path, '/api/rest_v1/page/summary/Aurora_(singer)');
        return http.Response(
          jsonEncode({
            'type': 'standard',
            'title': 'Aurora (singer)',
            'extract': 'Aurora Aksnes is a Norwegian singer and songwriter.',
          }),
          200,
        );
      });

      final candidate =
          (await WikipediaArtistProvider(client).searchByName('Aurora')).single;
      expect(candidate.bio,
          'Aurora Aksnes is a Norwegian singer and songwriter.');
      expect(candidate.imageUrl, isNull);
    });

    test('skips a disambiguation page', () async {
      final client = MockClient((request) async {
        if (request.url.path == '/w/api.php') {
          return http.Response(
            jsonEncode({
              'query': {
                'search': [
                  {'title': 'Muse'},
                ],
              },
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'type': 'disambiguation',
            'title': 'Muse',
            'extract': 'Muse may refer to:',
          }),
          200,
        );
      });
      expect(await WikipediaArtistProvider(client).searchByName('Muse'),
          isEmpty);
    });
  });

  group('artistInfoProvider fallback order (G10)', () {
    ProviderContainer containerWith(List<ArtistMetadataProvider> providers) {
      final container = ProviderContainer(overrides: [
        artistMetadataProvidersProvider.overrideWithValue(providers),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('fills a biography-only answer with the next provider portrait',
        () async {
      final container = containerWith([
        _FakeProvider(name: 'Last.fm', bio: 'Norwegian singer.'),
        _FakeProvider(name: 'iTunes', imageUrl: 'https://img/600.jpg'),
      ]);
      final info = await container.read(artistInfoProvider('Aurora').future);
      expect(info.imageUrl, 'https://img/600.jpg');
      expect(info.imageSource, 'iTunes');
      expect(info.bio, 'Norwegian singer.');
      expect(info.bioSource, 'Last.fm');
    });

    test('stops asking once both halves are known', () async {
      var laterCalls = 0;
      final container = containerWith([
        _FakeProvider(
          name: 'Last.fm',
          bio: 'Biography.',
          imageUrl: 'https://img/a.jpg',
        ),
        _FakeProvider(name: 'iTunes', onCall: () => laterCalls++),
      ]);
      final info = await container.read(artistInfoProvider('Aurora').future);
      expect(info.isComplete, isTrue);
      expect(laterCalls, 0);
    });

    test('a failing provider does not block the others', () async {
      final container = containerWith([
        _FakeProvider(name: 'Last.fm', fails: true),
        _FakeProvider(name: 'iTunes', imageUrl: 'https://img/600.jpg'),
        _FakeProvider(name: 'Wikipedia', bio: 'From Wikipedia.'),
      ]);
      final info = await container.read(artistInfoProvider('Aurora').future);
      expect(info.imageUrl, 'https://img/600.jpg');
      expect(info.bio, 'From Wikipedia.');
      expect(info.bioSource, 'Wikipedia');
    });

    test('an empty artist name makes no lookup', () async {
      var calls = 0;
      final container = containerWith([
        _FakeProvider(name: 'iTunes', onCall: () => calls++),
      ]);
      final info = await container.read(artistInfoProvider('   ').future);
      expect(info.isEmpty, isTrue);
      expect(calls, 0);
    });
  });
}
