
import "dart:convert";
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../lyrics/data/lyrics_providers.dart';

/// A search result from an online metadata provider.
class MetadataCandidate {
  const MetadataCandidate({
    required this.source,
    required this.title,
    required this.artist,
    this.album,
    this.albumArtist,
    this.year,
    this.trackNumber,
    this.artworkUrl,
    this.musicBrainzId,
  });

  final String source;
  final String title;
  final String artist;
  final String? album;
  final String? albumArtist;
  final int? year;
  final int? trackNumber;
  final String? artworkUrl;
  final String? musicBrainzId;
}

/// Artist portrait and biography for the artist screen (G10).
///
/// The two halves can come from different providers, so each carries the label
/// of the source that supplied it; the screen credits the biography.
class ArtistInfo {
  const ArtistInfo({
    this.imageUrl,
    this.bio,
    this.imageSource,
    this.bioSource,
  });

  final String? imageUrl;
  final String? bio;
  final String? imageSource;
  final String? bioSource;

  bool get isEmpty => imageUrl == null && bio == null;
  bool get isComplete => imageUrl != null && bio != null;

  static const none = ArtistInfo();
}

/// A search result from an online metadata provider for artists.
class ArtistMetadataCandidate {
  const ArtistMetadataCandidate({
    required this.source,
    required this.name,
    this.bio,
    this.imageUrl,
  });

  final String source;
  final String name;
  final String? bio;
  final String? imageUrl;
}

/// An artist metadata lookup service.
abstract class ArtistMetadataProvider {
  String get id;
  String get label;

  Future<List<ArtistMetadataCandidate>> searchByName(String name);
}

/// Last.fm artist metadata provider.
class LastFmArtistProvider implements ArtistMetadataProvider {
  LastFmArtistProvider(this._client, this._key);

  final http.Client _client;
  final String _key;

  @override
  String get id => 'lastfm_artist';

  @override
  String get label => 'Last.fm Artist';

  @override
  Future<List<ArtistMetadataCandidate>> searchByName(String name) async {
    // Without a key Last.fm is skipped entirely (no request), and the keyless
    // iTunes/Wikipedia providers still fill the artist screen (G10).
    if (_key.trim().isEmpty) return const [];
    final uri = Uri.parse(
      'https://ws.audioscrobbler.com/2.0/?method=artist.getInfo'
      '&api_key=${Uri.encodeQueryComponent(_key)}&format=json'
      '&artist=${Uri.encodeQueryComponent(name)}',
    );
    final response = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final artist = json['artist'] as Map?;
    if (artist == null) return const [];
    return [
      ArtistMetadataCandidate(
        source: label,
        name: artist['name'] as String? ?? name,
        bio: _biography(artist['bio']),
        imageUrl: _largestImage(artist['image'] as List?),
      ),
    ];
  }

  /// Last.fm keeps the prose in `content`. `published` is a date, which earlier
  /// versions displayed as if it were the biography.
  static String? _biography(Object? bio) {
    if (bio is! Map) return null;
    final content = (bio['content'] as String?)?.trim();
    final raw = (content == null || content.isEmpty)
        ? (bio['summary'] as String?)?.trim()
        : content;
    if (raw == null || raw.isEmpty) return null;
    // Both fields end in a "Read more on Last.fm" link.
    final cleaned = _stripHtml(raw.split('Read more').first);
    return cleaned.isEmpty ? null : cleaned;
  }

  static String? _largestImage(List? images) {
    String? found;
    for (final image in images ?? const []) {
      if (image is! Map) continue;
      final url = image['#text'] as String?;
      if (url == null || url.isEmpty) continue;
      // Last.fm serves one shared grey star for artists without a picture;
      // treating it as an image would hide a real iTunes portrait.
      if (url.contains('2a96cbd8b46e442fc41c2b86b821562f')) continue;
      found = url;
    }
    return found;
  }
}

/// iTunes Search: keyless, so an artist portrait works without Last.fm.
///
/// iTunes has no artist biography and its artist entity carries no artwork, so
/// the portrait comes from the artist's first album cover.
class ItunesArtistProvider implements ArtistMetadataProvider {
  ItunesArtistProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'itunes_artist';

  @override
  String get label => 'iTunes';

  @override
  Future<List<ArtistMetadataCandidate>> searchByName(String name) async {
    final artist = await _search(name, 'musicArtist');
    final album = await _search(name, 'album');
    final artwork = (album?['artworkUrl100'] as String?)
        ?.replaceAll('100x100', '600x600');
    if (artist == null && artwork == null) return const [];
    return [
      ArtistMetadataCandidate(
        source: label,
        name: artist?['artistName'] as String? ?? name,
        imageUrl: artwork,
      ),
    ];
  }

  /// Only the result whose artist name matches exactly: iTunes folds tribute
  /// and cover acts into a name search, and their art is not this artist.
  Future<Map?> _search(String name, String entity) async {
    final uri = Uri.https('itunes.apple.com', '/search', {
      'media': 'music',
      'entity': entity,
      'limit': '5',
      'term': name,
    });
    final response = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map;
    final results = json['results'];
    if (results is! List) return null;
    final wanted = name.trim().toLowerCase();
    for (final entry in results.whereType<Map>()) {
      final artistName = entry['artistName'] as String?;
      if (artistName != null && artistName.trim().toLowerCase() == wanted) {
        return entry;
      }
    }
    return null;
  }
}

/// Wikipedia's REST summary: keyless prose, so the biography half of G10 does
/// not depend on a Last.fm key. The extract is CC-BY-SA, which is why the
/// artist screen credits the source.
class WikipediaArtistProvider implements ArtistMetadataProvider {
  WikipediaArtistProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'wikipedia_artist';

  @override
  String get label => 'Wikipedia';

  @override
  Future<List<ArtistMetadataCandidate>> searchByName(String name) async {
    final title = await _pageTitle(name);
    if (title == null) return const [];
    // The title stays unencoded here so Uri escapes it once; pre-encoding would
    // turn "Aurora (singer)" into a %25-escaped path that 404s.
    final response = await _client.get(
      Uri.https(
        'en.wikipedia.org',
        '/api/rest_v1/page/summary/${title.replaceAll(' ', '_')}',
      ),
      headers: const {'User-Agent': 'Sayuri/1.0 (music player)'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map;
    if (json['type'] == 'disambiguation') return const [];
    final extract = (json['extract'] as String?)?.trim();
    if (extract == null || extract.isEmpty) return const [];
    return [
      ArtistMetadataCandidate(
        source: label,
        name: json['title'] as String? ?? name,
        bio: extract,
      ),
    ];
  }

  /// Search first: the bare artist name is often a disambiguation page
  /// ("Nirvana", "Muse"), while `"<name> band"` lands on the article.
  Future<String?> _pageTitle(String name) async {
    final response = await _client.get(
      Uri.https('en.wikipedia.org', '/w/api.php', {
        'action': 'query',
        'list': 'search',
        'srsearch': '$name band',
        'srlimit': '1',
        'format': 'json',
      }),
      headers: const {'User-Agent': 'Sayuri/1.0 (music player)'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map;
    final hits = (json['query'] as Map?)?['search'];
    if (hits is! List || hits.isEmpty) return null;
    final title = (hits.first as Map)['title'] as String?;
    if (title == null || title.trim().isEmpty) return null;
    return title.trim();
  }
}

/// Wikidata: the artist portrait through SPARQL (G44).
///
/// Oto's `C1731` queries Wikidata as
/// `SELECT ?image WHERE { ?item wdt:P434 "<mbid>". ?item wdt:P18 ?image. }`
/// (`rest/wikidata/models/SparqlResponse`), then rewrites an `http://` result to
/// `https://`. Sayuri does not always have the MusicBrainz id, so the query
/// matches by the artist's English label (`rdfs:label`), still asks for the P18
/// image and still rewrites the scheme. The result is an **image**, not a
/// biography: Wikipedia remains the prose provider.
class WikidataArtistProvider implements ArtistMetadataProvider {
  WikidataArtistProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'wikidata_artist';

  @override
  String get label => 'Wikidata';

  static const _artistClasses = [
    'wd:Q5', // human
    'wd:Q215380', // musical group
    'wd:Q5741069', // musical duo
    'wd:Q2088357', // musical ensemble
  ];

  @override
  Future<List<ArtistMetadataCandidate>> searchByName(String name) async {
    if (name.trim().isEmpty) return const [];
    final escaped = name.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
    final query = '''
SELECT ?image WHERE {
  ?item rdfs:label "$escaped"@en .
  ?item wdt:P31 ?type .
  VALUES ?type { ${_artistClasses.join(' ')} }
  ?item wdt:P18 ?image .
}
LIMIT 1
''';
    final uri = Uri.https('query.wikidata.org', '/sparql', {
      'query': query,
      'format': 'json',
    });
    final response = await _client.get(
      uri,
      headers: const {
        'User-Agent': 'Sayuri/1.0 (music player)',
        'Accept': 'application/sparql-results+json',
      },
    ).timeout(const Duration(seconds: 15));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final bindings =
        ((json['results'] as Map?)?['bindings'] as List?) ?? const [];
    if (bindings.isEmpty) return const [];
    final first = bindings.first as Map;
    final rawImage = ((first['image'] as Map?)?['value'] as String?)?.trim();
    if (rawImage == null || rawImage.isEmpty) return const [];
    // Commons returns `http://`; Oto upgrades it so Android's cleartext policy
    // does not drop the portrait.
    final image = rawImage.startsWith('http://')
        ? rawImage.replaceFirst('http://', 'https://')
        : rawImage;
    return [
      ArtistMetadataCandidate(
        source: label,
        name: name,
        imageUrl: image,
      ),
    ];
  }
}

/// Merges candidate results from every provider that answered.
///
/// The first portrait and the first biography each win, so a Last.fm answer
/// with prose but no picture still picks up the iTunes portrait instead of
/// losing both halves the way an all-or-nothing lookup did.
ArtistInfo mergeArtistInfo(Iterable<ArtistMetadataCandidate> candidates) {
  String? imageUrl, imageSource, bio, bioSource;
  for (final candidate in candidates) {
    if (imageUrl == null) {
      final url = candidate.imageUrl?.trim();
      if (url != null && url.isNotEmpty) {
        imageUrl = url;
        imageSource = candidate.source;
      }
    }
    if (bio == null) {
      final text = candidate.bio?.trim();
      if (text != null && text.isNotEmpty) {
        bio = text;
        bioSource = candidate.source;
      }
    }
  }
  return ArtistInfo(
    imageUrl: imageUrl,
    bio: bio,
    imageSource: imageSource,
    bioSource: bioSource,
  );
}

/// Strips the HTML and entities Last.fm returns around its prose.
String _stripHtml(String value) => value
    .replaceAll(RegExp(r'<[^>]*>'), ' ')
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&nbsp;', ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// The available artist metadata providers, best first.
final artistMetadataProvidersProvider =
    Provider<List<ArtistMetadataProvider>>((ref) {
  final client = ref.watch(httpClientProvider);
  final key = ref.watch(settingsProvider).lastfmApiKey;
  return [
    // Last.fm's biography is richer than Wikipedia's summary, but it needs a
    // personal key; it answers without a request when the key is empty.
    LastFmArtistProvider(client, key),
    ItunesArtistProvider(client),
    WikidataArtistProvider(client),
    WikipediaArtistProvider(client),
  ];
});

/// The portrait and biography shown on the artist screen (G10).
final artistInfoProvider = FutureProvider.family<ArtistInfo, String>(
  (ref, name) async {
    final query = name.trim();
    if (query.isEmpty) return ArtistInfo.none;
    final candidates = <ArtistMetadataCandidate>[];
    for (final provider in ref.watch(artistMetadataProvidersProvider)) {
      // Stop once both halves exist, so a configured Last.fm key costs one
      // request rather than three.
      if (mergeArtistInfo(candidates).isComplete) break;
      try {
        candidates.addAll(await provider.searchByName(query));
      } catch (_) {
        // One provider being down must not hide the others.
      }
    }
    return mergeArtistInfo(candidates);
  },
);

/// A song metadata lookup service.
abstract class MetadataProvider {
  String get id;
  String get label;

  Future<List<MetadataCandidate>> search(String title, String artist);
}

class ItunesProvider implements MetadataProvider {
  ItunesProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'itunes';
  @override
  String get label => 'iTunes Search';

  @override
  Future<List<MetadataCandidate>> search(String title, String artist) async {
    final uri = Uri.parse(
      'https://itunes.apple.com/search?media=music&entity=song&limit=5'
      '&term=${Uri.encodeQueryComponent('$title $artist')}',
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final results = json['results'] as List? ?? const [];
    return [
      for (final entry in results.whereType<Map>())
        MetadataCandidate(
          source: label,
          title: entry['trackName'] as String? ?? title,
          artist: entry['artistName'] as String? ?? artist,
          album: entry['collectionName'] as String?,
          albumArtist: entry['artistName'] as String?,
          year: int.tryParse(
            '${entry['releaseDate'] ?? ''}'.split('-').first,
          ),
          trackNumber: entry['trackNumber'] as int?,
          artworkUrl: (entry['artworkUrl100'] as String?)
              ?.replaceAll('100x100', '600x600'),
        ),
    ];
  }
}

class DeezerProvider implements MetadataProvider {
  DeezerProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'deezer';
  @override
  String get label => 'Deezer';

  @override
  Future<List<MetadataCandidate>> search(String title, String artist) async {
    final uri = Uri.parse(
      'https://api.deezer.com/search?limit=5'
      // Deezer's field syntax often matches nothing; its plain search is stable.
      '&q=${Uri.encodeQueryComponent('$title $artist')}',
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final data = json['data'] as List? ?? const [];
    return [
      for (final entry in data.whereType<Map>())
        MetadataCandidate(
          source: label,
          title: (entry['title'] as String?) ?? title,
          artist: ((entry['artist'] as Map?)?['name'] as String?) ?? artist,
          album: (entry['album'] as Map?)?['title'] as String?,
          artworkUrl: (entry['album'] as Map?)?['cover_xl'] as String?,
        ),
    ];
  }
}

class MusicBrainzProvider implements MetadataProvider {
  MusicBrainzProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'musicbrainz';
  @override
  String get label => 'MusicBrainz';

  @override
  Future<List<MetadataCandidate>> search(String title, String artist) async {
    final query = Uri.encodeQueryComponent(
      'recording:"$title" AND artist:"$artist"',
    );
    final uri = Uri.parse(
      'https://musicbrainz.org/ws/2/recording?fmt=json&limit=5&query=$query',
    );
    // MusicBrainz asks for a descriptive User-Agent and throttles bursts; a
    // short retry turns its occasional 503 into a normal answer.
    var response = await _client.get(
      uri,
      headers: const {
        'User-Agent': 'Sayuri/1.0 (https://github.com/sayuri-player)',
      },
    ).timeout(const Duration(seconds: 15));
    for (var attempt = 0; attempt < 2; attempt++) {
      if (response.statusCode == 200) break;
      if (response.statusCode != 503 && response.statusCode != 429) break;
      await Future<void>.delayed(const Duration(seconds: 2));
      response = await _client.get(
        uri,
        headers: const {
          'User-Agent': 'Sayuri/1.0 (https://github.com/sayuri-player)',
        },
      ).timeout(const Duration(seconds: 15));
    }
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final recordings = json['recordings'] as List? ?? const [];
    return [
      for (final entry in recordings.whereType<Map>())
        MetadataCandidate(
          source: label,
          title: entry['title'] as String? ?? title,
          artist: ((entry['artist-credit'] as List?) ?? const [])
              .whereType<Map>()
              .map((credit) => credit['name'] as String? ?? '')
              .join(', '),
          album: _firstReleaseField(entry, 'title'),
          year: int.tryParse(_firstReleaseField(entry, 'date')?.split('-').first ?? ''),
          musicBrainzId: _firstReleaseField(entry, 'id'),
        ),
    ];
  }

  static String? _firstReleaseField(Map entry, String key) {
    for (final release in (entry['releases'] as List?) ?? const []) {
      if (release is Map && release[key] is String) {
        return release[key] as String;
      }
    }
    return null;
  }
}

class LastFmProvider implements MetadataProvider {
  LastFmProvider(this._client, this._key);

  final http.Client _client;
  final String _key;

  @override
  String get id => 'lastfm';
  @override
  String get label => 'Last.fm';

  @override
  Future<List<MetadataCandidate>> search(String title, String artist) async {
    if (_key.trim().isEmpty) return const [];
    final uri = Uri.parse(
      'https://ws.audioscrobbler.com/2.0/?method=track.getInfo'
      '&api_key=${Uri.encodeQueryComponent(_key)}&format=json'
      '&artist=${Uri.encodeQueryComponent(artist)}'
      '&track=${Uri.encodeQueryComponent(title)}',
    );
    final response = await _client
        .get(uri)
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final track = json['track'] as Map?;
    if (track == null) return const [];
    final album = track['album'] as Map?;
    return [
      MetadataCandidate(
        source: label,
        title: track['name'] as String? ?? title,
        artist: ((track['artist'] as Map?)?['name'] as String?) ?? artist,
        album: album?['title'] as String?,
        artworkUrl: _largestImage(album),
      ),
    ];
  }

  static String? _largestImage(Map? album) {
    String? found;
    for (final image in (album?['image'] as List?) ?? const []) {
      if (image is Map) {
        final url = image['#text'] as String?;
        if (url != null && url.isNotEmpty) found = url;
      }
    }
    return found;
  }
}

/// The Cover Art Archive front cover for a MusicBrainz release.
String coverArtUrl(String releaseId) =>
    'https://coverartarchive.org/release/$releaseId/front-500';

/// Runs every enabled provider and merges the results.
class MetadataService {
  MetadataService({required this.providers, required this.enabled});

  final List<MetadataProvider> providers;
  final Set<String> enabled;

  Future<List<MetadataCandidate>> search(Song song) async {
    final results = <MetadataCandidate>[];
    for (final provider in providers) {
      if (!enabled.contains(provider.id)) continue;
      try {
        results.addAll(
          await provider.search(song.title, song.displayArtist),
        );
      } catch (_) {
        // A single provider failing must not hide the others.
      }
    }
    return results;
  }

  /// The best cover art for a candidate, falling back to Fanart-style URLs.
  static Future<String?> artworkFor(
    MetadataCandidate candidate,
    http.Client client,
  ) async {
    if (candidate.artworkUrl != null && candidate.artworkUrl!.isNotEmpty) {
      return candidate.artworkUrl;
    }
    final mbid = candidate.musicBrainzId;
    if (mbid == null || mbid.isEmpty) return null;
    final url = coverArtUrl(mbid);
    try {
      final response = await client
          .head(Uri.parse(url))
          .timeout(const Duration(seconds: 8));
      return response.statusCode == 200 ? url : null;
    } catch (_) {
      return null;
    }
  }
}

final metadataProvidersProvider = Provider<List<MetadataProvider>>((ref) {
  final client = ref.watch(httpClientProvider);
  final key = ref.watch(settingsProvider).lastfmApiKey;
  return [
    ItunesProvider(client),
    DeezerProvider(client),
    MusicBrainzProvider(client),
    LastFmProvider(client, key),
  ];
});

final metadataServiceProvider = Provider<MetadataService>((ref) {
  final settings = ref.watch(settingsProvider);
  return MetadataService(
    providers: ref.watch(metadataProvidersProvider),
    enabled: settings.metadataProviders.toSet(),
  );
});

