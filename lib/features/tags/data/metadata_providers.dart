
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

/// Artist information from Last.fm or other sources.
class ArtistInfo {
  const ArtistInfo({this.imageUrl, this.bio});

  final String? imageUrl;
  final String? bio;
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
    if (_key.trim().isEmpty) return const [];
    final uri = Uri.parse(
      'https://ws.audioscrobbler.com/2.0/?method=artist.getInfo'
      '&api_key=$_key&format=json&artist=${Uri.encodeQueryComponent(name)}',
    );
    final response = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return const [];
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final artist = json['artist'] as Map?;
    if (artist == null) return const [];
    final image = _largestImage(artist['image'] as List?);
    final bio = artist['bio']?['published'] as String?;
    return [
      ArtistMetadataCandidate(
        source: label,
        name: artist['name'] as String? ?? name,
        bio: bio,
        imageUrl: image,
      ),
    ];
  }

  static String? _largestImage(List? images) {
    String? found;
    for (final image in images ?? const []) {
      if (image is Map) {
        final url = image['#text'] as String?;
        if (url != null && url.isNotEmpty) found = url;
      }
    }
    return found;
  }
}

/// A cache for artist images that persists across sessions.
class ArtistImageCache {
  ArtistImageCache._();

  /// Looks up artist info from the metadata providers.
  static Future<ArtistInfo?> lookupArtistInfo(
    String artistName,
    List<ArtistMetadataProvider> providers,
    http.Client client,
  ) async {
    for (final provider in providers) {
      try {
        final results = await provider.searchByName(artistName);
        if (results.isNotEmpty) {
          final candidate = results.first;
          return ArtistInfo(
            imageUrl: candidate.imageUrl,
            bio: candidate.bio,
          );
        }
      } catch (_) {
        // Continue to next provider
      }
    }
    return null;
  }
}

/// The available artist metadata providers.
final artistMetadataProvidersProvider = Provider<List<ArtistMetadataProvider>>((ref) {
  final client = ref.watch(httpClientProvider);
  final key = ref.watch(settingsProvider).lastfmApiKey;
  return [
    LastFmArtistProvider(client, key),
  ];
});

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
      '&api_key=$_key&format=json'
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

