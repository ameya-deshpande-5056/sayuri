import 'dart:math';

import '../../../core/models/models.dart';

enum RepeatMode { off, all, one }

enum ShuffleMode { off, albums, songs }

/// The playback queue: an ordered list of songs plus a cursor.
///
/// Every operation returns a new queue, which keeps the player controller free
/// of mutation bugs and makes queue behaviour directly unit testable.
class PlayQueue {
  PlayQueue({
    List<Song> songs = const [],
    int index = 0,
    this.repeat = RepeatMode.off,
    this.shuffle = ShuffleMode.off,
    List<int>? sourceOrder,
    Random? random,
  })  : songs = List.unmodifiable(songs),
        _index = songs.isEmpty ? -1 : index.clamp(0, songs.length - 1),
        _sourceOrder = List.unmodifiable(
          sourceOrder ?? songs.map((s) => s.id).toList(),
        ),
        _random = random ?? Random();

  factory PlayQueue.start(
    List<Song> songs, {
    int index = 0,
    RepeatMode repeat = RepeatMode.off,
    ShuffleMode shuffle = ShuffleMode.off,
    Random? random,
  }) =>
      PlayQueue(
        songs: songs,
        index: index,
        repeat: repeat,
        shuffle: shuffle,
        random: random,
      ).setShuffle(shuffle);

  static PlayQueue empty([Random? random]) => PlayQueue(random: random);

  final List<Song> songs;
  final int _index;
  final RepeatMode repeat;
  final ShuffleMode shuffle;
  final List<int> _sourceOrder;
  final Random _random;

  int get index => _index;
  int get length => songs.length;
  bool get isEmpty => songs.isEmpty;
  bool get isNotEmpty => songs.isNotEmpty;

  Song? get current =>
      _index >= 0 && _index < songs.length ? songs[_index] : null;

  Song? get nextSong {
    if (songs.isEmpty) return null;
    if (_index + 1 < songs.length) return songs[_index + 1];
    if (repeat == RepeatMode.all) return songs.first;
    return null;
  }

  Song? get previousSong {
    if (songs.isEmpty) return null;
    if (_index > 0) return songs[_index - 1];
    if (repeat == RepeatMode.all) return songs.last;
    return null;
  }

  bool get hasCurrent => current != null;

  bool get hasNext => nextSong != null;

  bool get hasPrevious => previousSong != null;

  /// The remaining songs, used by the queue sheet's "up next" section.
  List<Song> get upcoming =>
      _index < 0 ? songs : songs.sublist((_index + 1).clamp(0, songs.length));

  bool contains(int songId) => songs.any((s) => s.id == songId);

  PlayQueue _copy({
    List<Song>? songs,
    int? index,
    RepeatMode? repeat,
    ShuffleMode? shuffle,
    List<int>? sourceOrder,
  }) =>
      PlayQueue(
        songs: songs ?? this.songs,
        index: index ?? _index,
        repeat: repeat ?? this.repeat,
        shuffle: shuffle ?? this.shuffle,
        sourceOrder: sourceOrder ?? _sourceOrder,
        random: _random,
      );

  PlayQueue jumpTo(int index) {
    if (songs.isEmpty) return this;
    return _copy(index: index.clamp(0, songs.length - 1));
  }

  PlayQueue jumpToSong(int songId) {
    final at = songs.indexWhere((s) => s.id == songId);
    return at < 0 ? this : jumpTo(at);
  }

  /// Advance one track. Returns `null` when playback should stop.
  ///
  /// [automatic] distinguishes a track ending on its own from the user pressing
  /// "next": repeat-one only replays on automatic advances.
  PlayQueue? advance({bool automatic = false}) {
    if (songs.isEmpty) return null;
    if (automatic && repeat == RepeatMode.one) return this;
    if (_index + 1 < songs.length) return jumpTo(_index + 1);
    if (repeat == RepeatMode.all) return jumpTo(0);
    return null;
  }

  PlayQueue? rewind({bool restartFirst = false}) {
    if (songs.isEmpty) return null;
    if (_index > 0) return jumpTo(_index - 1);
    if (repeat == RepeatMode.all) return jumpTo(songs.length - 1);
    return restartFirst ? jumpTo(0) : null;
  }

  PlayQueue appendAll(List<Song> extra) {
    if (extra.isEmpty) return this;
    final existing = songs.map((s) => s.id).toSet();
    final additions = extra.where((s) => !existing.contains(s.id)).toList();
    if (additions.isEmpty) return this;
    return _copy(
      songs: [...songs, ...additions],
      index: _index < 0 ? 0 : _index,
      sourceOrder: [..._sourceOrder, ...additions.map((s) => s.id)],
    );
  }

  /// Inserts a song right after the current one (or starts playback if empty).
  PlayQueue playNext(Song song) {
    if (songs.isEmpty) {
      return _copy(songs: [song], index: 0, sourceOrder: [song.id]);
    }
    final without = [...songs]..removeWhere((s) => s.id == song.id);
    final at = (_index + 1).clamp(0, without.length);
    without.insert(at, song);
    final sourceOrder = [..._sourceOrder];
    if (!sourceOrder.contains(song.id)) sourceOrder.insert(0, song.id);
    return _copy(songs: without, index: _index, sourceOrder: sourceOrder);
  }

  PlayQueue addNext(List<Song> next) {
    var queue = this;
    for (final song in next) {
      queue = queue.playNext(song);
    }
    return queue;
  }

  PlayQueue removeAt(int index) {
    if (index < 0 || index >= songs.length) return this;
    final copy = [...songs]..removeAt(index);
    if (copy.isEmpty) {
      return _copy(songs: const [], index: -1);
    }
    final newIndex = index < _index
        ? _index - 1
        : (index == _index ? _index.clamp(0, copy.length - 1) : _index);
    return _copy(songs: copy, index: newIndex);
  }

  PlayQueue removeSong(int songId) {
    final at = songs.indexWhere((s) => s.id == songId);
    return at < 0 ? this : removeAt(at);
  }

  PlayQueue reorder(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= songs.length) return this;
    if (newIndex < 0 || newIndex >= songs.length) return this;
    if (oldIndex == newIndex) return this;
    final currentSongId = current?.id;
    final copy = [...songs];
    final song = copy.removeAt(oldIndex);
    copy.insert(newIndex, song);
    final newIndexForCurrent =
        currentSongId == null ? -1 : copy.indexWhere((s) => s.id == currentSongId);
    return _copy(songs: copy, index: newIndexForCurrent < 0 ? _index : newIndexForCurrent);
  }

  PlayQueue setRepeat(RepeatMode mode) => _copy(repeat: mode);

  PlayQueue setShuffle(ShuffleMode mode) {
    if (mode == shuffle) return _copy();
    if (songs.isEmpty) return _copy(shuffle: mode);
    if (mode == ShuffleMode.off) {
      // Restore the order in which songs were added, keeping the current song
      // selected.
      final currentId = current?.id;
      final byId = {for (final song in songs) song.id: song};
      final restored = <Song>[
        for (final id in _sourceOrder)
          if (byId.containsKey(id)) byId[id]!,
      ];
      // Anything appended after the source order snapshot stays at the end.
      for (final song in songs) {
        if (!restored.any((s) => s.id == song.id)) restored.add(song);
      }
      final index = currentId == null
          ? 0
          : restored.indexWhere((s) => s.id == currentId).clamp(0, restored.length - 1);
      return _copy(songs: restored, index: index, shuffle: mode);
    }
    // Every track stays in the queue: the current one is pinned first and the
    // rest are shuffled behind it.
    final currentSong = current;
    final others = [
      for (final song in songs)
        if (currentSong == null || song.id != currentSong.id) song,
    ]..shuffle(_random);
    if (mode == ShuffleMode.albums) {
      // Keep album runs together.
      others.sort((a, b) {
        final albumA = a.displayAlbum.toLowerCase();
        final albumB = b.displayAlbum.toLowerCase();
        final byAlbum = albumA.compareTo(albumB);
        return byAlbum != 0
            ? byAlbum
            : (a.trackNumber ?? 0).compareTo(b.trackNumber ?? 0);
      });
    }
    final reordered = <Song>[
      if (currentSong != null) currentSong,
      ...others,
    ];
    return _copy(songs: reordered, index: 0, shuffle: mode);
  }

  /// Moves the current track to [songId], used by "jump to current track".
  PlayQueue moveCursorTo(int songId) => jumpToSong(songId);

  /// Updates song metadata/favourites from [byId] and drops removed songs.
  PlayQueue refreshSongs(Map<int, Song> byId) {
    if (songs.isEmpty) return this;
    final currentId = current?.id;
    final nextSongs = <Song>[];
    final nextOrder = <int>[];
    for (final song in songs) {
      final updated = byId[song.id];
      if (updated != null) {
        nextSongs.add(updated);
      }
    }
    for (final id in _sourceOrder) {
      if (byId.containsKey(id)) nextOrder.add(id);
    }
    if (nextSongs.isEmpty) {
      return _copy(songs: const [], index: -1, sourceOrder: const []);
    }
    var nextIndex = currentId == null
        ? 0
        : nextSongs.indexWhere((s) => s.id == currentId);
    if (nextIndex < 0) {
      nextIndex = _index.clamp(0, nextSongs.length - 1);
    }
    return _copy(songs: nextSongs, index: nextIndex, sourceOrder: nextOrder);
  }
}
