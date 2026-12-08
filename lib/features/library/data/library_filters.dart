import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';

/// The library duration filter (G35).
///
/// Short notifications, voice notes and hour-long mixes are excluded from the
/// song lists without touching the files, so the filter can be changed back at
/// any time. A bound of zero disables that side.
class DurationFilter {
  const DurationFilter({this.min = Duration.zero, this.max = Duration.zero});

  final Duration min;
  final Duration max;

  bool get isActive => min > Duration.zero || max > Duration.zero;

  factory DurationFilter.fromSettings(AppSettings settings) => DurationFilter(
        min: Duration(milliseconds: settings.minDurationMs),
        max: Duration(milliseconds: settings.maxDurationMs),
      );

  /// Durations that are zero are unknown (a file that failed to probe) and are
  /// kept, so the filter never hides a song just because its duration is
  /// missing.
  bool allows(Song song) {
    if (!isActive) return true;
    if (song.duration <= Duration.zero) return true;
    if (min > Duration.zero && song.duration < min) return false;
    if (max > Duration.zero && song.duration > max) return false;
    return true;
  }

  List<Song> apply(List<Song> songs) =>
      isActive ? songs.where(allows).toList() : songs;

  Map<String, Object?> toJson() => {
        'minMs': min.inMilliseconds,
        'maxMs': max.inMilliseconds,
      };
}

/// A one-track album is a single (G36).
bool isSingle(Album album) => album.songCount <= 1;

/// Applies the "Include singles" choice to an album list.
List<Album> filterSingles(List<Album> albums, {required bool includeSingles}) =>
    includeSingles ? albums : albums.where((a) => !isSingle(a)).toList();

/// Keys used by the artwork override store (G37).
class ArtworkKeys {
  const ArtworkKeys._();

  static String album(Album album) => 'album:${album.name}\u0000${album.artist}';
  static String artist(Artist artist) => 'artist:${artist.name}';
  static String playlist(Playlist playlist) => 'playlist:${playlist.id}';

  static String albumKey(String name, String artist) =>
      'album:$name\u0000$artist';
}

/// Applies the stored covers over the scanned ones (G37).
List<Album> applyAlbumArtwork(
  List<Album> albums,
  Map<String, String> overrides,
) {
  if (overrides.isEmpty) return albums;
  return [
    for (final album in albums)
      if (overrides[ArtworkKeys.album(album)] != null)
        album.copyWith(artworkPath: overrides[ArtworkKeys.album(album)])
      else
        album,
  ];
}

List<Artist> applyArtistArtwork(
  List<Artist> artists,
  Map<String, String> overrides,
) {
  if (overrides.isEmpty) return artists;
  return [
    for (final artist in artists)
      if (overrides[ArtworkKeys.artist(artist)] != null)
        artist.copyWith(artworkPath: overrides[ArtworkKeys.artist(artist)])
      else
        artist,
  ];
}

List<Playlist> applyPlaylistArtwork(
  List<Playlist> playlists,
  Map<String, String> overrides,
) {
  if (overrides.isEmpty) return playlists;
  return [
    for (final playlist in playlists)
      if (overrides[ArtworkKeys.playlist(playlist)] != null)
        playlist.copyWith(
          artworkPath: overrides[ArtworkKeys.playlist(playlist)],
        )
      else
        playlist,
  ];
}

/// The windowed smart playlists (G46): a configurable number of days instead of
/// a fixed one.
List<Song> recentlyAddedWithin(List<Song> songs, int days, {DateTime? now}) {
  if (days <= 0) return songs.take(100).toList();
  final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days));
  final copy = [...songs]
    ..sort((a, b) =>
        (b.dateAdded ?? DateTime(0)).compareTo(a.dateAdded ?? DateTime(0)));
  return copy
      .where((s) => s.dateAdded != null && s.dateAdded!.isAfter(cutoff))
      .take(100)
      .toList();
}

List<Song> recentlyPlayedWithin(List<Song> songs, int days, {DateTime? now}) {
  final cutoff = (now ?? DateTime.now()).subtract(Duration(days: days));
  final copy = [...songs]
    ..sort((a, b) =>
        (b.lastPlayed ?? DateTime(0)).compareTo(a.lastPlayed ?? DateTime(0)));
  return copy
      .where((s) =>
          s.lastPlayed != null &&
          (days <= 0 || s.lastPlayed!.isAfter(cutoff)))
      .take(100)
      .toList();
}
