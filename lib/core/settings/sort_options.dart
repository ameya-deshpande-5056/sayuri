/// Library sort choices (G8).
///
/// These live in core settings because the chosen order is persistence state
/// that travels with [AppSettings]; the SQL clause on [SongsSort] is only how
/// the songs query consumes the choice.
library;

/// Order for the songs list.
enum SongsSort {
  title('Title', 'title COLLATE NOCASE ASC'),
  artist('Artist', 'artist COLLATE NOCASE ASC, title COLLATE NOCASE'),
  album('Album', 'album COLLATE NOCASE ASC, disc_number, track_number'),
  dateAdded('Recently added', 'date_added DESC'),
  duration('Duration', 'duration_ms ASC'),
  mostPlayed('Most played', 'play_count DESC, title COLLATE NOCASE');

  const SongsSort(this.label, this.orderBy);
  final String label;
  final String orderBy;
}

/// Order shared by the album, artist, genre and folder lists.
enum CollectionSort {
  name('Name'),
  songCount('Song count');

  const CollectionSort(this.label);
  final String label;
}

/// Order for the playlists list. Pinned playlists stay first in every order.
enum PlaylistSort {
  name('Name'),
  songCount('Song count'),
  recentlyUpdated('Recently updated');

  const PlaylistSort(this.label);
  final String label;
}
