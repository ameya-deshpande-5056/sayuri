import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../tags/data/scoped_tag_writer.dart';
import '../../tags/data/tag_io.dart';
import 'lrc.dart';
import 'ttml.dart';

export 'lrc.dart';
export 'ttml.dart';

/// Error categories for online lyrics providers so the resolution pipeline
/// can distinguish genuine absence of lyrics from recoverable failures.
enum LyricsErrorKind {
  network,
  tls,
  timeout,
  rateLimited,
  auth,
  serverError,
  invalidResponse,
}

/// Typed exception thrown by [LyricsProvider] implementations on recoverable
/// transport, HTTP, or payload errors.
class LyricsProviderException implements Exception {
  const LyricsProviderException(this.kind, [this.message = '']);

  final LyricsErrorKind kind;
  final String message;

  @override
  String toString() => 'LyricsProviderException($kind, $message)';
}

/// Where a set of lyrics came from.
class LyricsResult {
  const LyricsResult({
    required this.lyrics,
    required this.provider,
    this.sidecarPath,
    this.error,
    this.attemptedProviders = const [],
    this.providerErrors = const {},
  });

  final Lyrics lyrics;
  final String provider;
  final String? sidecarPath;
  final String? error;

  /// Providers queried during this resolution, in the order attempted.
  final List<String> attemptedProviders;

  /// Friendly error messages for each provider that failed, keyed by provider
  /// label, so fallback failures are observable instead of silently dropped.
  final Map<String, String> providerErrors;

  bool get hasProviderErrors => providerErrors.isNotEmpty;

  /// Concise summary of failed providers for UI diagnostics without exposing
  /// raw transport or TLS stack details.
  String? get providerErrorSummary => providerErrors.isEmpty
      ? null
      : providerErrors.entries
          .map((e) => '${e.key}: ${e.value}')
          .join('\n');

  static const none = LyricsResult(
    lyrics: Lyrics(),
    provider: 'none',
  );
}

/// A remote lyrics lookup service.
abstract class LyricsProvider {
  String get id;
  String get label;

  Future<Lyrics?> search(Song song);
}

/// Validates and scores candidate tracks returned by online lyrics APIs so
/// unrelated songs are rejected even when a partial title matches.
class LyricsTrackMatcher {
  const LyricsTrackMatcher._();

  static String normalize(String input) {
    var s = _stripSuffixes(input).toLowerCase();
    s = s.replaceAll(RegExp(r'[^\p{L}\p{N}\s]', unicode: true), ' ');
    s = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s;
  }

  static Set<String> _tokens(String input) {
    final norm = normalize(input);
    if (norm.isEmpty) return const {};
    return norm.split(' ').where((t) => t.isNotEmpty).toSet();
  }

  static double _tokenOverlap(String a, String b) {
    final ta = _tokens(a);
    final tb = _tokens(b);
    if (ta.isEmpty || tb.isEmpty) return 0.0;
    final intersection = ta.intersection(tb).length;
    final union = ta.union(tb).length;
    return union == 0 ? 0.0 : intersection / union;
  }

  /// Returns a match score >= 0 if [candidateTitle]/[candidateArtist]/[candidateDuration]
  /// is a plausible match for [requested], or -1 if it should be rejected.
  static int scoreMatch({
    required Song requested,
    required String? candidateTitle,
    String? candidateArtist,
    Duration? candidateDuration,
    String? candidateAlbum,
  }) {
    final rawTitle = candidateTitle?.trim() ?? '';
    if (rawTitle.isEmpty) return -1;

    final reqTitle = normalize(requested.title);
    final candTitle = normalize(rawTitle);
    if (reqTitle.isEmpty || candTitle.isEmpty) return -1;

    var score = 0;
    final exactTitle = reqTitle == candTitle;
    if (exactTitle) {
      score += 50;
    } else {
      final contains = (candTitle.length >= 4 && reqTitle.contains(candTitle)) ||
          (reqTitle.length >= 4 && candTitle.contains(reqTitle));
      final overlap = _tokenOverlap(reqTitle, candTitle);
      if (!contains && overlap < 0.6) {
        return -1;
      }
      score += (overlap * 40).round();
    }

    // Validate duration if both sides provide one.
    if (requested.duration > Duration.zero &&
        candidateDuration != null &&
        candidateDuration > Duration.zero) {
      final diffSec = (requested.duration - candidateDuration).abs().inSeconds;
      if (diffSec > 20) return -1;
      if (diffSec <= 2) {
        score += 25;
      } else if (diffSec <= 6) {
        score += 15;
      } else {
        score += 5;
      }
    }

    // Validate artist when both sides provide a real artist name.
    final reqArtistRaw = requested.displayArtist;
    final hasReqArtist =
        reqArtistRaw != 'Unknown artist' && reqArtistRaw.trim().isNotEmpty;
    final candArtistRaw = candidateArtist?.trim() ?? '';
    if (hasReqArtist && candArtistRaw.isNotEmpty) {
      final reqArtist = normalize(reqArtistRaw);
      final candArtist = normalize(candArtistRaw);
      if (reqArtist.isNotEmpty && candArtist.isNotEmpty) {
        final artistExact = reqArtist == candArtist;
        final artistContains =
            candArtist.contains(reqArtist) || reqArtist.contains(candArtist);
        final artistOverlap = _tokenOverlap(reqArtist, candArtist);
        if (artistExact) {
          score += 30;
        } else if (artistContains || artistOverlap >= 0.4) {
          score += 20;
        } else {
          // Allow minor artist mismatch only if title is exact AND duration is very close.
          final closeDuration = requested.duration > Duration.zero &&
              candidateDuration != null &&
              candidateDuration > Duration.zero &&
              (requested.duration - candidateDuration).abs().inSeconds <= 3;
          if (!(exactTitle && closeDuration)) {
            return -1;
          }
        }
      }
    }

    final reqAlbum = requested.album?.trim() ?? '';
    final candAlbum = candidateAlbum?.trim() ?? '';
    if (reqAlbum.isNotEmpty && candAlbum.isNotEmpty) {
      if (normalize(reqAlbum) == normalize(candAlbum)) {
        score += 10;
      }
    }

    return score;
  }

  static bool isMatch({
    required Song requested,
    required String? candidateTitle,
    String? candidateArtist,
    Duration? candidateDuration,
    String? candidateAlbum,
  }) =>
      scoreMatch(
        requested: requested,
        candidateTitle: candidateTitle,
        candidateArtist: candidateArtist,
        candidateDuration: candidateDuration,
        candidateAlbum: candidateAlbum,
      ) >=
      0;
}

Map<String, dynamic> _decodeJsonMap(String body) {
  final decoded = jsonDecode(body);
  if (decoded is Map<String, dynamic>) return decoded;
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  throw const LyricsProviderException(
    LyricsErrorKind.invalidResponse,
    'Expected JSON object',
  );
}

List<dynamic> _decodeJsonList(String body) {
  final decoded = jsonDecode(body);
  if (decoded is List) return decoded;
  throw const LyricsProviderException(
    LyricsErrorKind.invalidResponse,
    'Expected JSON array',
  );
}

void _throwForHttpStatus(int statusCode) {
  if (statusCode == 200 || statusCode == 404) return;
  if (statusCode == 429) {
    throw const LyricsProviderException(
      LyricsErrorKind.rateLimited,
      'HTTP 429',
    );
  }
  if (statusCode == 401 || statusCode == 403) {
    throw LyricsProviderException(
      LyricsErrorKind.auth,
      'HTTP $statusCode',
    );
  }
  if (statusCode >= 500) {
    throw LyricsProviderException(
      LyricsErrorKind.serverError,
      'HTTP $statusCode',
    );
  }
  throw LyricsProviderException(
    LyricsErrorKind.invalidResponse,
    'HTTP $statusCode',
  );
}

Lyrics? _lyricsFromLrclibItem(Map<String, dynamic> json) {
  final synced = json['syncedLyrics'] as String?;
  if (synced != null && synced.trim().isNotEmpty) {
    final parsed = LrcParser.parse(synced);
    if (!parsed.isEmpty) return parsed;
  }
  final plain = json['plainLyrics'] as String?;
  if (plain != null && plain.trim().isNotEmpty) {
    return Lyrics(plain: plain);
  }
  return null;
}

/// LRCLIB: an open, no-key synced lyrics database.
class LrclibProvider implements LyricsProvider {
  LrclibProvider(this._client);

  final http.Client _client;
  static const _timeout = Duration(seconds: 12);
  static const _headers = {'User-Agent': 'Sayuri/1.0 (music player)'};

  @override
  String get id => 'lrclib';
  @override
  String get label => 'LRCLIB';

  @override
  Future<Lyrics?> search(Song song) async {
    final title = _stripSuffixes(song.title);
    final artist =
        song.displayArtist == 'Unknown artist' ? '' : song.displayArtist;
    final exactUri = Uri.https('lrclib.net', '/api/get', {
      'track_name': title,
      'artist_name': artist,
      'album_name': song.album ?? '',
      if (song.duration > Duration.zero)
        'duration': (song.duration.inMilliseconds / 1000).round().toString(),
    });
    final response = await _client
        .get(exactUri, headers: _headers)
        .timeout(_timeout);
    _throwForHttpStatus(response.statusCode);
    if (response.statusCode == 200) {
      final json = _decodeJsonMap(response.body);
      final candTitle = json['trackName'] as String?;
      final candArtist = json['artistName'] as String?;
      final candDurationSec = (json['duration'] as num?)?.round();
      final isValid = candTitle == null ||
          LyricsTrackMatcher.isMatch(
            requested: song,
            candidateTitle: candTitle,
            candidateArtist: candArtist,
            candidateDuration: candDurationSec != null
                ? Duration(seconds: candDurationSec)
                : null,
            candidateAlbum: json['albumName'] as String?,
          );
      if (isValid) {
        final parsed = _lyricsFromLrclibItem(json);
        if (parsed != null) return parsed;
      }
    }

    // Fallback to /api/search when /api/get returns 404 or no usable lyrics.
    final searchUri = Uri.https('lrclib.net', '/api/search', {
      'track_name': title,
      if (artist.isNotEmpty) 'artist_name': artist,
    });
    final searchResponse = await _client
        .get(searchUri, headers: _headers)
        .timeout(_timeout);
    _throwForHttpStatus(searchResponse.statusCode);
    if (searchResponse.statusCode != 200) return null;

    final list = _decodeJsonList(searchResponse.body);
    Lyrics? bestLyrics;
    var bestScore = -1;
    var bestSynced = false;

    for (final raw in list) {
      if (raw is! Map) continue;
      final item = Map<String, dynamic>.from(raw);
      final lyrics = _lyricsFromLrclibItem(item);
      if (lyrics == null || lyrics.isEmpty) continue;
      final durSec = (item['duration'] as num?)?.round();
      final score = LyricsTrackMatcher.scoreMatch(
        requested: song,
        candidateTitle: item['trackName'] as String?,
        candidateArtist: item['artistName'] as String?,
        candidateDuration: durSec != null ? Duration(seconds: durSec) : null,
        candidateAlbum: item['albumName'] as String?,
      );
      if (score < 0) continue;
      final isBetter = score > bestScore ||
          (score == bestScore && lyrics.isSynced && !bestSynced);
      if (isBetter) {
        bestScore = score;
        bestLyrics = lyrics;
        bestSynced = lyrics.isSynced;
      }
    }
    return bestLyrics;
  }
}

/// NetEase Cloud Music's public search + lyric endpoints.
class NeteaseProvider implements LyricsProvider {
  NeteaseProvider(this._client);

  final http.Client _client;
  static const _timeout = Duration(seconds: 12);
  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://music.163.com/',
    'Origin': 'https://music.163.com',
    'Accept': 'application/json',
  };

  @override
  String get id => 'netease';
  @override
  String get label => 'NetEase';

  @override
  Future<Lyrics?> search(Song song) async {
    final query = Uri.encodeQueryComponent(
      '${_stripSuffixes(song.title)} ${song.displayArtist == 'Unknown artist' ? '' : song.displayArtist}',
    );
    final result = await _client
        .get(
          Uri.parse(
            'https://music.163.com/api/search/get/web?s=$query&type=1&limit=5',
          ),
          headers: _headers,
        )
        .timeout(_timeout);
    _throwForHttpStatus(result.statusCode);
    if (result.statusCode != 200) return null;

    final json = _decodeJsonMap(result.body);
    final songs = (json['result'] as Map?)?['songs'] as List?;
    if (songs == null || songs.isEmpty) return null;

    final ranked = <({int score, Object id})>[];
    for (final raw in songs) {
      if (raw is! Map) continue;
      final id = raw['id'];
      if (id == null) continue;
      final name = raw['name'] as String?;
      final artistsList = raw['artists'] as List?;
      final artistNames = artistsList
          ?.whereType<Map>()
          .map((a) => a['name']?.toString() ?? '')
          .where((s) => s.isNotEmpty)
          .join(' ');
      final durMs = (raw['duration'] as num?)?.round();
      final albumName = (raw['album'] as Map?)?['name'] as String?;
      final score = LyricsTrackMatcher.scoreMatch(
        requested: song,
        candidateTitle: name,
        candidateArtist: artistNames,
        candidateDuration:
            durMs != null && durMs > 0 ? Duration(milliseconds: durMs) : null,
        candidateAlbum: albumName,
      );
      if (score >= 0) {
        ranked.add((score: score, id: id));
      }
    }
    ranked.sort((a, b) => b.score.compareTo(a.score));

    for (final candidate in ranked.take(2)) {
      final lyric = await _client
          .get(
            Uri.parse(
              'https://music.163.com/api/song/lyric?id=${candidate.id}&lv=1&kv=1&tv=-1',
            ),
            headers: _headers,
          )
          .timeout(_timeout);
      _throwForHttpStatus(lyric.statusCode);
      if (lyric.statusCode != 200) continue;
      final body = _decodeJsonMap(lyric.body);
      final lrc = (body['lrc'] as Map?)?['lyric'] as String?;
      if (lrc != null && lrc.trim().isNotEmpty) {
        final parsed = LrcParser.parse(lrc);
        if (!parsed.isEmpty) return parsed;
      }
    }
    return null;
  }
}

/// Kugou's public lyrics endpoints.
class KugouProvider implements LyricsProvider {
  KugouProvider(this._client);

  final http.Client _client;
  static const _timeout = Duration(seconds: 12);
  static const _headers = {
    'User-Agent':
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
    'Referer': 'https://www.kugou.com/',
    'Origin': 'https://www.kugou.com',
    'Accept': 'application/json',
  };

  @override
  String get id => 'kugou';
  @override
  String get label => 'Kugou';

  @override
  Future<Lyrics?> search(Song song) async {
    final strippedTitle = _stripSuffixes(song.title);
    final artist =
        song.displayArtist == 'Unknown artist' ? '' : song.displayArtist;
    final keyword = Uri.encodeQueryComponent('$strippedTitle $artist'.trim());
    final search = await _client
        .get(
          Uri.parse(
            'https://mobilecdn.kugou.com/api/v3/search/song?format=json&pagesize=5&page=1&keyword=$keyword',
          ),
          headers: _headers,
        )
        .timeout(_timeout);
    _throwForHttpStatus(search.statusCode);
    if (search.statusCode != 200) return null;

    final json = _decodeJsonMap(search.body);
    final list = (json['data'] as Map?)?['info'] as List?;

    String? bestHash;
    int bestDurationMs =
        song.duration > Duration.zero ? song.duration.inMilliseconds : 0;

    if (list != null && list.isNotEmpty) {
      var bestScore = -1;
      for (final raw in list) {
        if (raw is! Map) continue;
        final hash = raw['hash'] as String?;
        if (hash == null || hash.isEmpty) continue;
        final durSec = (raw['duration'] as num?)?.round();
        final candDur =
            durSec != null && durSec > 0 ? Duration(seconds: durSec) : null;
        final score = LyricsTrackMatcher.scoreMatch(
          requested: song,
          candidateTitle: raw['songname'] as String?,
          candidateArtist: raw['singername'] as String?,
          candidateDuration: candDur,
          candidateAlbum: raw['album_name'] as String?,
        );
        if (score > bestScore) {
          bestScore = score;
          bestHash = hash;
          if (bestDurationMs == 0 && candDur != null) {
            bestDurationMs = candDur.inMilliseconds;
          }
        }
      }
    }

    // If mobilecdn had no match, fall back to direct lyrics.kugou.com search
    // (matching Oto Music's Kugou client) when duration is known.
    final detailUri = bestHash != null
        ? Uri.parse(
            'https://krcs.kugou.com/search?ver=1&man=yes&client=mobi'
            '&keyword=${Uri.encodeQueryComponent(strippedTitle)}'
            '&duration=$bestDurationMs&hash=$bestHash',
          )
        : Uri.parse(
            'https://lyrics.kugou.com/search?ver=1&man=yes&client=pc&hash='
            '&keyword=${Uri.encodeQueryComponent(strippedTitle)}'
            '&duration=$bestDurationMs',
          );

    final detail = await _client.get(detailUri, headers: _headers).timeout(_timeout);
    _throwForHttpStatus(detail.statusCode);
    if (detail.statusCode != 200) return null;

    final detailJson = _decodeJsonMap(detail.body);
    final candidates = detailJson['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) return null;

    Map? chosen;
    var chosenScore = -1;
    for (final raw in candidates) {
      if (raw is! Map) continue;
      final id = raw['id'] as String?;
      final accessKey = raw['accesskey'] as String?;
      if (id == null || accessKey == null) continue;
      final candSong = raw['song'] as String?;
      final candSinger = raw['singer'] as String?;
      final candDurMs = (raw['duration'] as num?)?.round();
      final score = candSong != null
          ? LyricsTrackMatcher.scoreMatch(
              requested: song,
              candidateTitle: candSong,
              candidateArtist: candSinger,
              candidateDuration: candDurMs != null && candDurMs > 0
                  ? Duration(milliseconds: candDurMs)
                  : null,
            )
          : 0;
      if (score > chosenScore) {
        chosenScore = score;
        chosen = raw;
      }
    }
    if (chosen == null) return null;

    final id = chosen['id'] as String;
    final accessKey = chosen['accesskey'] as String;
    final download = await _client
        .get(
          Uri.parse(
            'https://lyrics.kugou.com/download?ver=1&client=pc&id=$id&accesskey=$accessKey&fmt=lrc&charset=utf8',
          ),
          headers: _headers,
        )
        .timeout(_timeout);
    _throwForHttpStatus(download.statusCode);
    if (download.statusCode != 200) return null;

    final downloadJson = _decodeJsonMap(download.body);
    final content = downloadJson['content'] as String?;
    if (content == null || content.isEmpty) return null;

    try {
      final decoded = utf8.decode(base64.decode(content), allowMalformed: true);
      final parsed = LrcParser.parse(decoded);
      return parsed.isEmpty ? null : parsed;
    } on FormatException catch (e) {
      throw LyricsProviderException(
        LyricsErrorKind.invalidResponse,
        'Invalid base64 lyrics payload: $e',
      );
    }
  }
}

/// Reads and writes lyrics files next to the audio file.
class LyricsFileStore {
  const LyricsFileStore._();

  static File? sidecar(Song song) {
    final candidate = File(p.setExtension(song.path, '.lrc'));
    return candidate.existsSync() ? candidate : null;
  }

  /// A TTML lyric file next to the song (G32).
  static File? ttmlSidecar(Song song) {
    final candidate = File(p.setExtension(song.path, '.ttml'));
    return candidate.existsSync() ? candidate : null;
  }

  static Lyrics? readSidecar(Song song) {
    final file = ttmlSidecar(song) ?? sidecar(song);
    if (file == null) return null;
    try {
      final raw = file.readAsStringSync();
      if (file.path.toLowerCase().endsWith('.ttml') ||
          TtmlParser.looksLikeTtml(raw)) {
        final parsed = TtmlParser.parse(raw);
        return parsed.isEmpty ? null : parsed;
      }
      return LrcParser.parse(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(Song song, Lyrics lyrics) async {
    final path = p.setExtension(song.path, '.lrc');
    await File(path).writeAsString(lyrics.toLrc(), flush: true);
  }

  static Future<void> deleteSidecar(Song song) async {
    final file = sidecar(song);
    if (file != null) await file.delete();
  }

  static Lyrics? readEmbedded(Song song) {
    try {
      final file = File(song.path);
      if (!file.existsSync()) return null;
      final raw = TagIO.read(file).lyrics;
      if (raw == null || raw.trim().isEmpty) return null;
      return LrcParser.parse(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveEmbedded(Song song, Lyrics lyrics) async {
    final file = File(song.path);
    if (!file.existsSync()) return;
    final existing = TagIO.read(file);
    await ScopedTagWriter.write(
      file,
      existing.copyWith(lyrics: lyrics.toLrc()),
      artwork: existing.artwork,
      artworkMime: existing.artworkMime,
    );
  }
}

String _stripSuffixes(String title) {
  var result = title;
  result = result.replaceAll(RegExp(r'\s*[\(\[](?:feat\.?|ft\.?|with)[^\)\]]*[\)\]]', caseSensitive: false), '');
  result = result.replaceAll(RegExp(r'\s*-\s*(?:remaster(?:ed)?)(?:\s*\d{4})?$', caseSensitive: false), '');
  return result.trim();
}

final httpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Canonical catalogue of supported online lyrics providers `(id, label)`.
const List<(String id, String label)> availableLyricsProviders = [
  ('lrclib', 'LRCLIB'),
  ('netease', 'NetEase'),
  ('kugou', 'Kugou'),
];

String lyricsProviderLabel(String id) {
  for (final entry in availableLyricsProviders) {
    if (entry.$1 == id) return entry.$2;
  }
  return id;
}

/// Enabled online providers, ordered according to [AppSettings.lyricsProviders].
final lyricsProvidersProvider = Provider<List<LyricsProvider>>((ref) {
  final client = ref.watch(httpClientProvider);
  final selectedIds = ref.watch(
    settingsProvider.select((s) => s.lyricsProviders),
  );
  final byId = <String, LyricsProvider Function()>{
    'lrclib': () => LrclibProvider(client),
    'netease': () => NeteaseProvider(client),
    'kugou': () => KugouProvider(client),
  };
  final resolved = <LyricsProvider>[];
  final seen = <String>{};
  for (final id in selectedIds) {
    final factory = byId[id];
    if (factory != null && seen.add(id)) {
      resolved.add(factory());
    }
  }
  if (resolved.isEmpty) {
    return [LrclibProvider(client), NeteaseProvider(client), KugouProvider(client)];
  }
  return resolved;
});

/// In-memory cache + in-flight deduplicator for online lyrics lookups.
///
/// Keyed by song id + normalized query metadata so custom query overrides
/// resolve independently, while valid cached lyrics are never overwritten by
/// an empty or failed response.
class LyricsCache {
  final Map<String, LyricsResult> _validCache = {};
  final Map<String, Future<LyricsResult>> _inFlight = {};

  static String keyFor(Song song) =>
      '${song.id}|${song.title.trim().toLowerCase()}|'
      '${song.displayArtist.trim().toLowerCase()}|'
      '${(song.album ?? '').trim().toLowerCase()}|'
      '${song.duration.inMilliseconds}';

  LyricsResult? get(String key) {
    final hit = _validCache[key];
    if (hit == null || hit.lyrics.isEmpty) return null;
    return hit;
  }

  /// Stores [result] only when it contains non-empty lyrics; never overwrites
  /// valid cached lyrics with an empty or failed response.
  void putIfValid(String key, LyricsResult result) {
    if (result.lyrics.isEmpty) return;
    _validCache[key] = result;
  }

  void invalidateSong(int songId) {
    final prefix = '$songId|';
    _validCache.removeWhere((k, _) => k.startsWith(prefix));
  }

  /// Resolves [key] through [providers], deduplicating concurrent requests
  /// for the same track/query and returning any valid cached result if all
  /// providers fail on a subsequent lookup.
  Future<LyricsResult> resolve(
    Song querySong,
    List<LyricsProvider> providers, {
    bool Function()? isCancelled,
  }) async {
    final key = keyFor(querySong);
    final cached = get(key);
    if (cached != null) return cached;

    final existing = _inFlight[key];
    if (existing != null) {
      return existing;
    }

    final future = _runPipeline(querySong, providers, key, isCancelled);
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight[key], future)) {
        _inFlight.remove(key);
      }
    }
  }

  Future<LyricsResult> _runPipeline(
    Song querySong,
    List<LyricsProvider> providers,
    String key,
    bool Function()? isCancelled,
  ) async {
    Object? lastError;
    var anyProviderReachable = false;
    final attempted = <String>[];
    final errors = <String, String>{};

    for (final provider in providers) {
      if (isCancelled?.call() ?? false) {
        return _validCache[key] ?? LyricsResult.none;
      }
      attempted.add(provider.label);
      try {
        final lyrics = await provider.search(querySong);
        if (isCancelled?.call() ?? false) {
          return _validCache[key] ?? LyricsResult.none;
        }
        anyProviderReachable = true;
        if (lyrics != null && !lyrics.isEmpty) {
          final result = LyricsResult(
            lyrics: lyrics,
            provider: provider.label,
            attemptedProviders: List.unmodifiable(attempted),
            providerErrors: Map.unmodifiable(errors),
          );
          putIfValid(key, result);
          return result;
        }
      } catch (error) {
        lastError = error;
        errors[provider.label] = friendlyNetworkError(error);
      }
    }

    // Never overwrite valid cached lyrics with an empty or failed response.
    final fallbackCached = get(key);
    if (fallbackCached != null) return fallbackCached;

    return LyricsResult(
      lyrics: const Lyrics(),
      provider: 'none',
      error: (anyProviderReachable || lastError == null)
          ? 'No lyrics found for this track.'
          : friendlyNetworkError(lastError),
      attemptedProviders: List.unmodifiable(attempted),
      providerErrors: Map.unmodifiable(errors),
    );
  }
}

final lyricsCacheProvider = Provider<LyricsCache>((ref) => LyricsCache());

/// Resolves lyrics for a song: sidecar first, then embedded, then online.
final songLyricsProvider =
    FutureProvider.family<LyricsResult, int>((ref, songId) async {
  var cancelled = false;
  ref.onDispose(() => cancelled = true);

  Song? song;
  for (final candidate in await ref.watch(allSongsProvider.future)) {
    if (candidate.id == songId) {
      song = candidate;
      break;
    }
  }
  if (song == null || cancelled) return LyricsResult.none;

  final sidecar = LyricsFileStore.readSidecar(song);
  if (sidecar != null && !sidecar.isEmpty) {
    final ttml = LyricsFileStore.ttmlSidecar(song);
    return LyricsResult(
      lyrics: sidecar,
      provider: 'local file',
      sidecarPath: ttml?.path ?? p.setExtension(song.path, '.lrc'),
    );
  }
  final embedded = LyricsFileStore.readEmbedded(song);
  if (embedded != null && !embedded.isEmpty) {
    return LyricsResult(lyrics: embedded, provider: 'embedded');
  }
  if (!ref.watch(settingsProvider).onlineLyricsEnabled) {
    return LyricsResult.none;
  }
  final override = ref.watch(lyricsQueryOverrideProvider(songId));
  final querySong = Song(
    id: song.id,
    path: song.path,
    title: (override.title?.trim().isNotEmpty ?? false)
        ? override.title!.trim()
        : song.title,
    artist: (override.artist?.trim().isNotEmpty ?? false)
        ? override.artist!.trim()
        : song.artist,
    albumArtist: song.albumArtist,
    album: song.album,
    genre: song.genre,
    duration: song.duration,
  );
  final providers = ref.watch(lyricsProvidersProvider);
  final cache = ref.watch(lyricsCacheProvider);
  return cache.resolve(
    querySong,
    providers,
    isCancelled: () => cancelled,
  );
});

/// Converts raw network, TLS, timeout, or parse exceptions into a concise
/// user-facing message without exposing internal stack/OpenSSL details.
String friendlyNetworkError(Object error) {
  if (error is LyricsProviderException) {
    switch (error.kind) {
      case LyricsErrorKind.tls:
        return 'Could not establish a secure connection to the lyrics service.';
      case LyricsErrorKind.network:
        return 'Network unavailable. Check your internet connection and try again.';
      case LyricsErrorKind.timeout:
        return 'Lyrics request timed out. Please try again.';
      case LyricsErrorKind.rateLimited:
        return 'Lyrics service is temporarily rate-limiting requests. Please try again later.';
      case LyricsErrorKind.auth:
        return 'Lyrics service rejected the request due to authorization.';
      case LyricsErrorKind.serverError:
        return 'Lyrics service is temporarily unavailable. Please try again later.';
      case LyricsErrorKind.invalidResponse:
        return 'Received an unexpected response from the lyrics service.';
    }
  }
  if (error is HandshakeException ||
      error is TlsException ||
      '$error'.contains('HandshakeException') ||
      '$error'.contains('CERTIFICATE_VERIFY_FAILED')) {
    return 'Could not establish a secure connection to the lyrics service.';
  }
  if (error is SocketException || error is http.ClientException) {
    return 'Network unavailable. Check your internet connection and try again.';
  }
  if (error is TimeoutException) {
    return 'Lyrics request timed out. Please try again.';
  }
  if (error is FormatException) {
    return 'Received an unexpected response from the lyrics service.';
  }
  return 'Could not load online lyrics right now.';
}

/// Manually overrides the artist/title used for an online lookup.
class LyricsSearchQuery {
  const LyricsSearchQuery({this.title, this.artist});

  final String? title;
  final String? artist;
}

final lyricsQueryOverrideProvider =
    StateProvider.family<LyricsSearchQuery, int>(
  (ref, _) => const LyricsSearchQuery(),
);

/// A shared editor used by the full player and the lyrics editor screen.
final currentSongProvider = Provider<Song?>((ref) {
  return ref.watch(playerControllerProvider).current;
});
