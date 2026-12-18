/// Core immutable domain models used by every feature of Sayuri.
///
/// These are plain value objects: the database layer produces them, the
/// playback layer consumes them and the UI renders them. Keep them free of
/// Flutter imports so they can be unit tested on a plain Dart VM.
library;

/// A single playable track on disk.
class Song {
  const Song({
    required this.id,
    required this.path,
    required this.title,
    required this.duration,
    this.artist,
    this.albumArtist,
    this.album,
    this.genre,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.composer,
    this.releaseType,
    this.sizeBytes,
    this.bitrate,
    this.sampleRate,
    this.channels,
    this.format,
    this.artworkPath,
    this.replayGainTrack,
    this.replayGainAlbum,
    this.isFavorite = false,
    this.playCount = 0,
    this.skipCount = 0,
    this.lastPlayed,
    this.dateAdded,
  });

  final int id;
  final String path;
  final String title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? discNumber;

  /// Writer credit and release kind (Album/EP/Single/Live/Remix), both edited
  /// by the tag editor (G43).
  final String? composer;
  final String? releaseType;

  final Duration duration;
  final int? sizeBytes;
  final int? bitrate;
  final int? sampleRate;
  final int? channels;
  final String? format;
  final String? artworkPath;

  /// ReplayGain in dB, track scope.
  final double? replayGainTrack;

  /// ReplayGain in dB, album scope.
  final double? replayGainAlbum;

  final bool isFavorite;
  final int playCount;
  final int skipCount;
  final DateTime? lastPlayed;
  final DateTime? dateAdded;

  /// Artist string split on the configured delimiter tokens.
  List<String> get artists => splitArtists(artist);

  List<String> get genres => splitGenres(genre);

  String get displayArtist => (artist == null || artist!.trim().isEmpty)
      ? 'Unknown artist'
      : artist!;

  String get displayAlbum => (album == null || album!.trim().isEmpty)
      ? 'Unknown album'
      : album!;

  String get libraryArtist => (albumArtist == null || albumArtist!.trim().isEmpty)
      ? displayArtist
      : albumArtist!;

  Song copyWith({
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    String? genre,
    int? year,
    int? trackNumber,
    int? discNumber,
    String? composer,
    String? releaseType,
    Duration? duration,
    String? artworkPath,
    double? replayGainTrack,
    double? replayGainAlbum,
    bool? isFavorite,
    int? playCount,
    int? skipCount,
    DateTime? lastPlayed,
  }) {
    return Song(
      id: id,
      path: path,
      title: title ?? this.title,
      artist: artist ?? this.artist,
      albumArtist: albumArtist ?? this.albumArtist,
      album: album ?? this.album,
      genre: genre ?? this.genre,
      year: year ?? this.year,
      trackNumber: trackNumber ?? this.trackNumber,
      discNumber: discNumber ?? this.discNumber,
      composer: composer ?? this.composer,
      releaseType: releaseType ?? this.releaseType,
      duration: duration ?? this.duration,
      sizeBytes: sizeBytes,
      bitrate: bitrate,
      sampleRate: sampleRate,
      channels: channels,
      format: format,
      artworkPath: artworkPath ?? this.artworkPath,
      replayGainTrack: replayGainTrack ?? this.replayGainTrack,
      replayGainAlbum: replayGainAlbum ?? this.replayGainAlbum,
      isFavorite: isFavorite ?? this.isFavorite,
      playCount: playCount ?? this.playCount,
      skipCount: skipCount ?? this.skipCount,
      lastPlayed: lastPlayed ?? this.lastPlayed,
      dateAdded: dateAdded,
    );
  }
}

/// An album, grouped by album name + album artist.
class Album {
  const Album({
    required this.name,
    required this.artist,
    required this.songCount,
    required this.duration,
    this.year,
    this.artworkPath,
    this.songIds = const [],
  });

  final String name;
  final String artist;
  final int songCount;
  final Duration duration;
  final int? year;
  final String? artworkPath;
  final List<int> songIds;

  Album copyWith({String? artworkPath}) => Album(
        name: name,
        artist: artist,
        songCount: songCount,
        duration: duration,
        year: year,
        artworkPath: artworkPath ?? this.artworkPath,
        songIds: songIds,
      );
}

/// An artist with at least one track in the library.
class Artist {
  const Artist({
    required this.name,
    required this.songCount,
    required this.albumCount,
    this.artworkPath,
    this.songIds = const [],
  });

  final String name;
  final int songCount;
  final int albumCount;
  final String? artworkPath;
  final List<int> songIds;

  Artist copyWith({String? artworkPath}) => Artist(
        name: name,
        songCount: songCount,
        albumCount: albumCount,
        artworkPath: artworkPath ?? this.artworkPath,
        songIds: songIds,
      );
}

/// A genre, grouped on the configured genre delimiters.
class Genre {
  const Genre({required this.name, required this.songCount, this.songIds = const []});

  final String name;
  final int songCount;
  final List<int> songIds;
}

/// An artist with play statistics, used by the Artists and Forgotten artists
/// home rows (G21).
class ArtistWithCount {
  const ArtistWithCount({
    required this.name,
    required this.songCount,
    required this.playCount,
    this.lastPlayed,
  });

  final String name;
  final int songCount;
  final int playCount;
  final DateTime? lastPlayed;
}

/// A user or smart playlist.
class Playlist {
  const Playlist({
    required this.id,
    required this.name,
    this.description,
    this.isSmart = false,
    this.isFavorite = false,
    this.songCount = 0,
    this.updatedAt,
    this.artworkPath,
    this.songIds = const [],
  });

  final int id;
  final String name;
  final String? description;
  final bool isSmart;
  final bool isFavorite;
  final int songCount;
  final DateTime? updatedAt;

  /// Custom cover chosen for this playlist (G37); null uses the first song's
  /// artwork.
  final String? artworkPath;
  final List<int> songIds;

  Playlist copyWith({String? artworkPath}) => Playlist(
        id: id,
        name: name,
        description: description,
        isSmart: isSmart,
        isFavorite: isFavorite,
        songCount: songCount,
        updatedAt: updatedAt,
        artworkPath: artworkPath ?? this.artworkPath,
        songIds: songIds,
      );

  bool get isFavorites => id == favoritesPlaylistId;

  static const int favoritesPlaylistId = -1;
}

/// The built-in smart playlists, resolved at read time rather than stored.
enum SmartPlaylist {
  favorites('Favorites'),
  recentlyAdded('Recently added'),
  recentlyPlayed('Recently played'),
  mostPlayed('Most played'),
  onRepeat('On repeat'),
  forgotten('Forgotten'),
  hiddenGems('Hidden gems');

  const SmartPlaylist(this.label);
  final String label;
}

/// Default delimiters used when splitting multi-value artist and genre tags.
class TagDelimiters {
  const TagDelimiters({
    this.artists = ',;',
    this.genres = ',;',
    this.artistWords = const [],
    this.multipleArtists = true,
    this.multipleGenres = true,
  });

  final String artists;
  final String genres;
  final List<String> artistWords;
  final bool multipleArtists;
  final bool multipleGenres;

  List<String> get artistTokens => _tokens(artists);
  List<String> get genreTokens => _tokens(genres);

  static List<String> _tokens(String raw) => raw
      .split('')
      .where((c) => c.trim().isNotEmpty && c != ' ')
      .toSet()
      .toList();
}

/// Split a raw artist tag into individual artists using [TagDelimiters].
List<String> splitArtists(String? raw, {TagDelimiters delimiters = const TagDelimiters()}) {
  if (!delimiters.multipleArtists) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isEmpty ? const [] : [trimmed];
  }
  return _split(raw, delimiters.artistTokens, words: delimiters.artistWords);
}

/// Split a raw genre tag into individual genres using [TagDelimiters].
List<String> splitGenres(String? raw, {TagDelimiters delimiters = const TagDelimiters()}) {
  if (!delimiters.multipleGenres) {
    final trimmed = raw?.trim() ?? '';
    return trimmed.isEmpty ? const [] : [trimmed];
  }
  return _split(raw, delimiters.genreTokens);
}

/// Splits [raw] into `(text, trailingSeparator)` segments for live previews.
List<({String text, String? separator})> splitWithSeparators(
  String? raw, {
  required List<String> tokens,
  List<String> words = const [],
  bool enabled = true,
}) {
  if (raw == null || raw.trim().isEmpty) return const [];
  if (!enabled) return [(text: raw.trim(), separator: null)];

  var working = raw;
  final placeholders = <String, String>{};
  var index = 0;

  working = working.replaceAllMapped(RegExp(r'\\(.)'), (m) {
    final key = '\u0000${index++}\u0000';
    placeholders[key] = m[1]!;
    return key;
  });

  final patterns = <String>[
    for (final token in tokens)
      if (token == '&') r'\s+&\s+' else RegExp.escape(token),
    for (final word in words)
      if (word.trim().isNotEmpty)
        '(?<!\\S)${RegExp.escape(word.trim())}(?!\\S)',
  ];

  if (patterns.isEmpty) {
    var restored = working;
    placeholders.forEach((k, v) => restored = restored.replaceAll(k, v));
    final trimmed = restored.trim();
    return trimmed.isEmpty ? const [] : [(text: trimmed, separator: null)];
  }

  final regex = RegExp(patterns.join('|'), caseSensitive: false);
  final matches = regex.allMatches(working).toList();
  if (matches.isEmpty) {
    var restored = working;
    placeholders.forEach((k, v) => restored = restored.replaceAll(k, v));
    final trimmed = restored.trim();
    return trimmed.isEmpty ? const [] : [(text: trimmed, separator: null)];
  }

  final rawSegments = <({String text, String? separator})>[];
  var cursor = 0;
  for (final match in matches) {
    final part = working.substring(cursor, match.start);
    final sep = working.substring(match.start, match.end).trim();
    rawSegments.add((text: part, separator: sep));
    cursor = match.end;
  }
  rawSegments.add((text: working.substring(cursor), separator: null));

  final out = <({String text, String? separator})>[];
  final seen = <String>{};
  for (var i = 0; i < rawSegments.length; i++) {
    var restored = rawSegments[i].text;
    placeholders.forEach((k, v) => restored = restored.replaceAll(k, v));
    final trimmed = restored.trim();
    if (trimmed.isEmpty) continue;
    if (seen.add(trimmed.toLowerCase())) {
      out.add((text: trimmed, separator: rawSegments[i].separator));
    }
  }
  if (out.isNotEmpty && out.last.separator != null) {
    out[out.length - 1] = (text: out.last.text, separator: null);
  }
  return out;
}

List<String> _split(
  String? raw,
  List<String> tokens, {
  List<String> words = const [],
}) {
  if (raw == null) return const [];
  if (raw.trim().isEmpty) return const [];
  var working = raw;
  final placeholders = <String, String>{};
  var index = 0;

  // Preserve backslash-escaped delimiters (e.g. "AC\/DC", "Myth \& Roid").
  working = working.replaceAllMapped(RegExp(r'\\(.)'), (m) {
    final key = '\u0000${index++}\u0000';
    placeholders[key] = m[1]!;
    return key;
  });

  var parts = <String>[working];
  for (final token in tokens) {
    final next = <String>[];
    for (final part in parts) {
      if (token == '&') {
        // Only split "&" when separated by whitespace (e.g. "A & B"), keeping
        // unspaced names like "MYTH&ROID" and "R&B" intact.
        next.addAll(part.split(RegExp(r'\s+&\s+')));
      } else {
        next.addAll(part.split(token));
      }
    }
    parts = next;
  }
  for (final word in words) {
    final trimmedWord = word.trim();
    if (trimmedWord.isEmpty) continue;
    final wordRegex = RegExp(
      '(?<!\\S)${RegExp.escape(trimmedWord)}(?!\\S)',
      caseSensitive: false,
    );
    final next = <String>[];
    for (final part in parts) {
      next.addAll(part.split(wordRegex));
    }
    parts = next;
  }
  placeholders.forEach((key, value) {
    parts = parts.map((p) => p.replaceAll(key, value)).toList();
  });
  final seen = <String>{};
  final out = <String>[];
  for (final part in parts) {
    final trimmed = part.trim();
    if (trimmed.isEmpty) continue;
    final lower = trimmed.toLowerCase();
    if (seen.add(lower)) out.add(trimmed);
  }
  return out;
}
