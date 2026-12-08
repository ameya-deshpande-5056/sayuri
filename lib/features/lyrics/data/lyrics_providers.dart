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

/// Where a set of lyrics came from.
class LyricsResult {
  const LyricsResult({
    required this.lyrics,
    required this.provider,
    this.sidecarPath,
    this.error,
  });

  final Lyrics lyrics;
  final String provider;
  final String? sidecarPath;
  final String? error;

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

/// LRCLIB: an open, no-key synced lyrics database.
class LrclibProvider implements LyricsProvider {
  LrclibProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'lrclib';
  @override
  String get label => 'LRCLIB';

  @override
  Future<Lyrics?> search(Song song) async {
    final title = _stripSuffixes(song.title);
    final artist = song.displayArtist == 'Unknown artist' ? '' : song.displayArtist;
    final uri = Uri.https('lrclib.net', '/api/get', {
      'track_name': title,
      'artist_name': artist,
      'album_name': song.album ?? '',
      if (song.duration > Duration.zero)
        'duration': (song.duration.inMilliseconds / 1000).round().toString(),
    });
    final response = await _client
        .get(uri, headers: const {'User-Agent': 'Sayuri/1.0 (music player)'})
        .timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) return null;
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    final synced = json['syncedLyrics'] as String?;
    if (synced != null && synced.trim().isNotEmpty) {
      return LrcParser.parse(synced);
    }
    final plain = json['plainLyrics'] as String?;
    if (plain != null && plain.trim().isNotEmpty) {
      return Lyrics(plain: plain);
    }
    return null;
  }
}

/// NetEase Cloud Music's public search + lyric endpoints.
class NeteaseProvider implements LyricsProvider {
  NeteaseProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'netease';
  @override
  String get label => 'NetEase';

  @override
  Future<Lyrics?> search(Song song) async {
    final query = Uri.encodeQueryComponent(
      '${song.title} ${song.displayArtist == 'Unknown artist' ? '' : song.displayArtist}',
    );
    final result = await _client.get(
      Uri.parse('https://music.163.com/api/search/get/web?s=$query&type=1&limit=5'),
      headers: const {'User-Agent': 'Sayuri/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (result.statusCode != 200) return null;
    final json = jsonDecode(result.body) as Map<String, dynamic>;
    final songs = (json['result'] as Map?)?['songs'] as List?;
    if (songs == null || songs.isEmpty) return null;
    final id = (songs.first as Map)['id'];
    final lyric = await _client.get(
      Uri.parse('https://music.163.com/api/song/lyric?id=$id&lv=1&kv=1&tv=-1'),
      headers: const {'User-Agent': 'Sayuri/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (lyric.statusCode != 200) return null;
    final body = jsonDecode(lyric.body) as Map<String, dynamic>;
    final lrc = (body['lrc'] as Map?)?['lyric'] as String?;
    if (lrc != null && lrc.trim().isNotEmpty) return LrcParser.parse(lrc);
    return null;
  }
}

/// Kugou's public lyrics endpoints.
class KugouProvider implements LyricsProvider {
  KugouProvider(this._client);

  final http.Client _client;

  @override
  String get id => 'kugou';
  @override
  String get label => 'Kugou';

  @override
  Future<Lyrics?> search(Song song) async {
    final keyword = Uri.encodeQueryComponent(
      '${song.title} ${song.displayArtist == 'Unknown artist' ? '' : song.displayArtist}',
    );
    final search = await _client.get(
      Uri.parse('https://mobilecdn.kugou.com/api/v3/search/song?format=json&pagesize=5&page=1&keyword=$keyword'),
      headers: const {'User-Agent': 'Sayuri/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (search.statusCode != 200) return null;
    final json = jsonDecode(search.body) as Map<String, dynamic>;
    final list = (json['data'] as Map?)?['info'] as List?;
    if (list == null || list.isEmpty) return null;
    final first = list.first as Map;
    final hash = first['hash'] as String?;
    final duration = first['duration'] as num?;
    if (hash == null) return null;
    final detail = await _client.get(
      Uri.parse('https://krcs.kugou.com/search?ver=1&man=yes&client=mobi'
          '&keyword=${Uri.encodeQueryComponent(song.title)}'
          '&duration=${duration?.toInt() ?? 0}&hash=$hash'),
      headers: const {'User-Agent': 'Sayuri/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (detail.statusCode != 200) return null;
    final detailJson = jsonDecode(detail.body) as Map<String, dynamic>;
    final candidates = detailJson['candidates'] as List?;
    if (candidates == null || candidates.isEmpty) return null;
    final id = (candidates.first as Map)['id'] as String?;
    final accessKey = (candidates.first as Map)['accesskey'] as String?;
    if (id == null || accessKey == null) return null;
    final download = await _client.get(
      Uri.parse('https://lyrics.kugou.com/download?ver=1&client=pc&id=$id&accesskey=$accessKey&fmt=lrc&charset=utf8'),
      headers: const {'User-Agent': 'Sayuri/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (download.statusCode != 200) return null;
    final downloadJson = jsonDecode(download.body) as Map<String, dynamic>;
    final content = downloadJson['content'] as String?;
    if (content == null || content.isEmpty) return null;
    final decoded = utf8.decode(base64.decode(content), allowMalformed: true);
    return LrcParser.parse(decoded);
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

/// All online providers, ordered by reliability.
final lyricsProvidersProvider = Provider<List<LyricsProvider>>((ref) {
  final client = ref.watch(httpClientProvider);
  return [
    LrclibProvider(client),
    NeteaseProvider(client),
    KugouProvider(client),
  ];
});

/// Resolves lyrics for a song: sidecar first, then online.
final songLyricsProvider =
    FutureProvider.family<LyricsResult, int>((ref, songId) async {
  Song? song;
  for (final candidate in await ref.watch(allSongsProvider.future)) {
    if (candidate.id == songId) {
      song = candidate;
      break;
    }
  }
  if (song == null) return LyricsResult.none;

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
  Object? lastError;
  var anyProviderReachable = false;
  for (final provider in ref.watch(lyricsProvidersProvider)) {
    try {
      final lyrics = await provider.search(querySong);
      anyProviderReachable = true;
      if (lyrics != null && !lyrics.isEmpty) {
        return LyricsResult(lyrics: lyrics, provider: provider.label);
      }
    } catch (error) {
      lastError = error;
    }
  }
  return LyricsResult(
    lyrics: const Lyrics(),
    provider: 'none',
    error: (anyProviderReachable || lastError == null)
        ? 'No lyrics found for this track.'
        : friendlyNetworkError(lastError),
  );
});

/// Converts raw network, TLS, timeout, or parse exceptions into a concise
/// user-facing message without exposing internal stack/OpenSSL details.
String friendlyNetworkError(Object error) {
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
