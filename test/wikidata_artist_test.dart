import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:sayuri/features/tags/data/metadata_providers.dart';

/// Oto's Wikidata lookup (`defpackage/C1731`) asks for the P18 image and
/// rewrites an `http://` result to `https://`; it does not return prose.
void main() {
  test('asks for the P18 image and upgrades http to https', () async {
    late Uri requested;
    late String query;
    final client = MockClient((request) async {
      requested = request.url;
      query = request.url.queryParameters['query'] ?? '';
      return http.Response(
        jsonEncode({
          'results': {
            'bindings': [
              {
                'image': {
                  'value':
                      'http://commons.wikimedia.org/wiki/Special:FilePath/Ado.jpg',
                },
              },
            ],
          },
        }),
        200,
      );
    });

    final candidates =
        await WikidataArtistProvider(client).searchByName('Ado');
    expect(requested.host, 'query.wikidata.org');
    expect(query, contains('wdt:P18'));
    expect(query, contains('rdfs:label "Ado"@en'));
    expect(candidates.single.imageUrl,
        startsWith('https://commons.wikimedia.org/'));
    expect(candidates.single.bio, isNull);
  });

  test('an empty result set contributes nothing', () async {
    final client = MockClient((request) async => http.Response(
          jsonEncode({
            'results': {'bindings': <Object>[]},
          }),
          200,
        ));
    expect(await WikidataArtistProvider(client).searchByName('Nobody'), isEmpty);
  });

  test('a failed request is empty rather than throwing', () async {
    final client = MockClient((request) async => http.Response('', 500));
    expect(await WikidataArtistProvider(client).searchByName('Ado'), isEmpty);
  });
}
