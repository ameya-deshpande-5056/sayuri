import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';

/// Raw-SQL Drift database.
///
/// The schema is declared as plain SQL (no code generation) so the data layer
/// stays readable and every query can be audited in one place.
class SayuriDatabase extends GeneratedDatabase {
  SayuriDatabase(super.executor);

  factory SayuriDatabase.open(String file) =>
      SayuriDatabase(NativeDatabase.createInBackground(File(file)));

  factory SayuriDatabase.memory() => SayuriDatabase(NativeDatabase.memory());

  /// Opens the on-disk database inside the app support directory.
  static Future<SayuriDatabase> openDefault() async {
    final dir = await getApplicationSupportDirectory();
    await Directory(dir.path).create(recursive: true);
    return SayuriDatabase.open(p.join(dir.path, 'sayuri.sqlite'));
  }

  @override
  Iterable<TableInfo<Table, dynamic>> get allTables => const [];

  @override
  int get schemaVersion => 4;

  /// The v1 → v2 step: per-song lookups (statistics, play counts, removing a
  /// song from a playlist) filtered on `song_id`, which had no index and
  /// scanned whole tables.
  static const List<String> _migrationV2 = [
    'CREATE INDEX IF NOT EXISTS idx_events_song ON play_events(song_id)',
    'CREATE INDEX IF NOT EXISTS idx_playlist_songs_song '
        'ON playlist_songs(song_id)',
  ];

  /// Schema upgrades by target version (G23). Each step runs once, when the
  /// stored `user_version` is older than its key, so an installed library is
  /// upgraded in place instead of being recreated.
  /// The v2 → v3 step: the extra tag fields the Oto tag editor edits
  /// ([G43] composer/release type) and the per-album/artist/playlist artwork
  /// overrides ([G37]).
  static const List<String> _migrationV3 = [
    'ALTER TABLE songs ADD COLUMN composer TEXT',
    'ALTER TABLE songs ADD COLUMN release_type TEXT',
    '''
    CREATE TABLE IF NOT EXISTS artwork_overrides (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      item_key TEXT NOT NULL,
      path TEXT NOT NULL,
      UNIQUE(kind, item_key)
    )
    ''',
  ];

  /// The v3 → v4 step: remove any video files that older scans indexed
  /// alongside audio tracks without resetting user playlists or audio rows.
  static const List<String> _migrationV4 = [
    "DELETE FROM songs WHERE "
        "LOWER(file_path) LIKE '%.mp4' OR LOWER(file_path) LIKE '%.mkv' OR "
        "LOWER(file_path) LIKE '%.avi' OR LOWER(file_path) LIKE '%.webm' OR "
        "LOWER(file_path) LIKE '%.mov' OR LOWER(file_path) LIKE '%.wmv' OR "
        "LOWER(file_path) LIKE '%.flv' OR LOWER(file_path) LIKE '%.m4v' OR "
        "LOWER(file_path) LIKE '%.3gp' OR LOWER(file_path) LIKE '%.3g2' OR "
        "LOWER(file_path) LIKE '%.ts' OR LOWER(file_path) LIKE '%.mts' OR "
        "LOWER(file_path) LIKE '%.m2ts' OR LOWER(file_path) LIKE '%.vob' OR "
        "LOWER(file_path) LIKE '%.ogv' OR LOWER(file_path) LIKE '%.mpg' OR "
        "LOWER(file_path) LIKE '%.mpeg'",
  ];

  static const Map<int, List<String>> _migrations = {
    2: _migrationV2,
    3: _migrationV3,
    4: _migrationV4,
  };

  /// Removes any non-audio/video rows from `songs` while keeping valid audio
  /// tracks intact. Returns the number of deleted rows.
  Future<int> purgeNonAudioSongs() async {
    return customUpdate(_migrationV4.first);
  }

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          for (final statement in _schema) {
            await customStatement(statement);
          }
        },
        onUpgrade: (m, from, to) async {
          final versions = _migrations.keys
              .where((version) => version > from && version <= to)
              .toList()
            ..sort();
          for (final version in versions) {
            for (final statement in _migrations[version]!) {
              await customStatement(statement);
            }
          }
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA foreign_keys = ON');
          await customStatement('PRAGMA journal_mode = WAL');
          await customStatement('''
            CREATE TABLE IF NOT EXISTS song_rules (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              path TEXT NOT NULL UNIQUE,
              blacklisted INTEGER NOT NULL DEFAULT 1
            )
          ''');
        },
      );

  /// The schema the first release shipped, kept unchanged: the migration test
  /// builds a v1 database from it, so an upgrade is tested against the file
  /// real installs actually have.
  static const List<String> schemaV1 = [
    '''
    CREATE TABLE songs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      file_path TEXT NOT NULL UNIQUE,
      title TEXT NOT NULL,
      artist TEXT,
      album_artist TEXT,
      album TEXT,
      genre TEXT,
      year INTEGER,
      track_number INTEGER,
      disc_number INTEGER,
      duration_ms INTEGER NOT NULL DEFAULT 0,
      size_bytes INTEGER,
      bitrate INTEGER,
      sample_rate INTEGER,
      channels INTEGER,
      format TEXT,
      artwork_path TEXT,
      replay_gain_track REAL,
      replay_gain_album REAL,
      is_favorite INTEGER NOT NULL DEFAULT 0,
      play_count INTEGER NOT NULL DEFAULT 0,
      skip_count INTEGER NOT NULL DEFAULT 0,
      last_played INTEGER,
      date_added INTEGER,
      date_modified INTEGER
    )
    ''',
    'CREATE INDEX idx_songs_artist ON songs(artist)',
    'CREATE INDEX idx_songs_album ON songs(album, album_artist)',
    'CREATE INDEX idx_songs_genre ON songs(genre)',
    'CREATE INDEX idx_songs_last_played ON songs(last_played)',
    '''
    CREATE TABLE playlists (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      name TEXT NOT NULL,
      description TEXT,
      is_smart INTEGER NOT NULL DEFAULT 0,
      is_favorite INTEGER NOT NULL DEFAULT 0,
      created_at INTEGER,
      updated_at INTEGER
    )
    ''',
    '''
    CREATE TABLE playlist_songs (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      playlist_id INTEGER NOT NULL,
      song_id INTEGER NOT NULL,
      position INTEGER NOT NULL,
      added_at INTEGER,
      UNIQUE(playlist_id, song_id)
    )
    ''',
    '''
    CREATE TABLE play_events (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      song_id INTEGER NOT NULL,
      played_at INTEGER NOT NULL,
      play_time_ms INTEGER NOT NULL DEFAULT 0,
      completed INTEGER NOT NULL DEFAULT 0
    )
    ''',
    'CREATE INDEX idx_events_time ON play_events(played_at)',
    '''
    CREATE TABLE pinned_items (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      item_type TEXT NOT NULL,
      item_id TEXT NOT NULL,
      position INTEGER NOT NULL DEFAULT 0,
      UNIQUE(item_type, item_id)
    )
    ''',
    '''
    CREATE TABLE impressions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      playlist_id INTEGER NOT NULL,
      song_id INTEGER NOT NULL,
      shown_at INTEGER NOT NULL
    )
    ''',
    '''
    CREATE TABLE folder_rules (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      path TEXT NOT NULL UNIQUE,
      blacklisted INTEGER NOT NULL DEFAULT 1
    )
    ''',
    '''
    CREATE TABLE IF NOT EXISTS song_rules (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      path TEXT NOT NULL UNIQUE,
      blacklisted INTEGER NOT NULL DEFAULT 1
    )
    ''',
  ];

  /// What a fresh install creates: every later migration step is folded in, so
  /// a new library and an upgraded one always end up identical.
  static const List<String> _schema = [...schemaV1, ..._migrationV2, ..._migrationV3];

  // ---------------------------------------------------------------- songs --

  Future<int> upsertSong(SongDraft draft) async {
    final existing = await customSelect(
      'SELECT id, date_added FROM songs WHERE file_path = ?',
      variables: [Variable.withString(draft.path)],
    ).getSingleOrNull();
    if (existing == null) {
      return customInsert(
        '''
        INSERT INTO songs (file_path, title, artist, album_artist, album, genre,
          year, track_number, disc_number, composer, release_type, duration_ms,
          size_bytes, bitrate, sample_rate, channels, format, artwork_path,
          replay_gain_track, replay_gain_album, date_added, date_modified)
        VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
        ''',
        variables: [
          Variable.withString(draft.path),
          Variable.withString(draft.title),
          Variable.withString(draft.artist ?? ''),
          Variable.withString(draft.albumArtist ?? ''),
          Variable.withString(draft.album ?? ''),
          Variable.withString(draft.genre ?? ''),
          Variable.withInt(draft.year ?? 0),
          Variable.withInt(draft.trackNumber ?? 0),
          Variable.withInt(draft.discNumber ?? 0),
          Variable.withString(draft.composer ?? ''),
          Variable.withString(draft.releaseType ?? ''),
          Variable.withInt(draft.duration?.inMilliseconds ?? 0),
          Variable.withInt(draft.sizeBytes ?? 0),
          Variable.withInt(draft.bitrate ?? 0),
          Variable.withInt(draft.sampleRate ?? 0),
          Variable.withInt(draft.channels ?? 0),
          Variable.withString(draft.format ?? ''),
          Variable.withString(draft.artworkPath ?? ''),
          _nullableReal(draft.replayGainTrack),
          _nullableReal(draft.replayGainAlbum),
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        ],
      );
    }
    await customUpdate(
      '''
      UPDATE songs SET title = ?, artist = ?, album_artist = ?, album = ?,
        genre = ?, year = ?, track_number = ?, disc_number = ?, composer = ?,
        release_type = ?, duration_ms = ?, size_bytes = ?, bitrate = ?,
        sample_rate = ?, channels = ?, format = ?, artwork_path = ?,
        replay_gain_track = ?, replay_gain_album = ?, date_modified = ?
      WHERE file_path = ?
      ''',
      variables: [
        Variable.withString(draft.title),
        Variable.withString(draft.artist ?? ''),
        Variable.withString(draft.albumArtist ?? ''),
        Variable.withString(draft.album ?? ''),
        Variable.withString(draft.genre ?? ''),
        Variable.withInt(draft.year ?? 0),
        Variable.withInt(draft.trackNumber ?? 0),
        Variable.withInt(draft.discNumber ?? 0),
        Variable.withString(draft.composer ?? ''),
        Variable.withString(draft.releaseType ?? ''),
        Variable.withInt(draft.duration?.inMilliseconds ?? 0),
        Variable.withInt(draft.sizeBytes ?? 0),
        Variable.withInt(draft.bitrate ?? 0),
        Variable.withInt(draft.sampleRate ?? 0),
        Variable.withInt(draft.channels ?? 0),
        Variable.withString(draft.format ?? ''),
        Variable.withString(draft.artworkPath ?? ''),
        _nullableReal(draft.replayGainTrack),
        _nullableReal(draft.replayGainAlbum),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        Variable.withString(draft.path),
      ],
    );
    return existing.read<int>('id');
  }

  /// Upserts [drafts] inside a single SQLite transaction, avoiding per-song
  /// commits and per-song existence lookups during library scans.
  Future<void> upsertSongs(List<SongDraft> drafts) async {
    if (drafts.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final existingRows = await customSelect(
        'SELECT file_path FROM songs',
      ).get();
      final existingPaths = <String>{
        for (final row in existingRows) row.read<String>('file_path'),
      };
      for (final draft in drafts) {
        if (existingPaths.add(draft.path)) {
          await customInsert(
            '''
            INSERT INTO songs (file_path, title, artist, album_artist, album,
              genre, year, track_number, disc_number, composer, release_type,
              duration_ms, size_bytes, bitrate, sample_rate, channels, format,
              artwork_path, replay_gain_track, replay_gain_album, date_added,
              date_modified)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ''',
            variables: [
              Variable.withString(draft.path),
              Variable.withString(draft.title),
              Variable.withString(draft.artist ?? ''),
              Variable.withString(draft.albumArtist ?? ''),
              Variable.withString(draft.album ?? ''),
              Variable.withString(draft.genre ?? ''),
              Variable.withInt(draft.year ?? 0),
              Variable.withInt(draft.trackNumber ?? 0),
              Variable.withInt(draft.discNumber ?? 0),
              Variable.withString(draft.composer ?? ''),
              Variable.withString(draft.releaseType ?? ''),
              Variable.withInt(draft.duration?.inMilliseconds ?? 0),
              Variable.withInt(draft.sizeBytes ?? 0),
              Variable.withInt(draft.bitrate ?? 0),
              Variable.withInt(draft.sampleRate ?? 0),
              Variable.withInt(draft.channels ?? 0),
              Variable.withString(draft.format ?? ''),
              Variable.withString(draft.artworkPath ?? ''),
              _nullableReal(draft.replayGainTrack),
              _nullableReal(draft.replayGainAlbum),
              Variable.withInt(now),
              Variable.withInt(now),
            ],
          );
        } else {
          await customUpdate(
            '''
            UPDATE songs SET title = ?, artist = ?, album_artist = ?,
              album = ?, genre = ?, year = ?, track_number = ?,
              disc_number = ?, composer = ?, release_type = ?, duration_ms = ?,
              size_bytes = ?, bitrate = ?, sample_rate = ?, channels = ?,
              format = ?, artwork_path = ?, replay_gain_track = ?,
              replay_gain_album = ?, date_modified = ?
            WHERE file_path = ?
            ''',
            variables: [
              Variable.withString(draft.title),
              Variable.withString(draft.artist ?? ''),
              Variable.withString(draft.albumArtist ?? ''),
              Variable.withString(draft.album ?? ''),
              Variable.withString(draft.genre ?? ''),
              Variable.withInt(draft.year ?? 0),
              Variable.withInt(draft.trackNumber ?? 0),
              Variable.withInt(draft.discNumber ?? 0),
              Variable.withString(draft.composer ?? ''),
              Variable.withString(draft.releaseType ?? ''),
              Variable.withInt(draft.duration?.inMilliseconds ?? 0),
              Variable.withInt(draft.sizeBytes ?? 0),
              Variable.withInt(draft.bitrate ?? 0),
              Variable.withInt(draft.sampleRate ?? 0),
              Variable.withInt(draft.channels ?? 0),
              Variable.withString(draft.format ?? ''),
              Variable.withString(draft.artworkPath ?? ''),
              _nullableReal(draft.replayGainTrack),
              _nullableReal(draft.replayGainAlbum),
              Variable.withInt(now),
              Variable.withString(draft.path),
            ],
          );
        }
      }
    });
  }

  Future<List<Song>> songs({
    String? query,
    String? where,
    List<Variable<Object>> variables = const [],
    String orderBy = 'title COLLATE NOCASE ASC',
    int? limit,
  }) async {
    final clauses = <String>[];
    if (where != null && where.isNotEmpty) clauses.add('($where)');
    if (query != null && query.trim().isNotEmpty) {
      clauses.add(
        '(title LIKE ?1 OR artist LIKE ?1 OR album LIKE ?1 OR genre LIKE ?1)',
      );
    }
    final sql = StringBuffer('SELECT * FROM songs');
    if (clauses.isNotEmpty) sql.write(' WHERE ${clauses.join(' AND ')}');
    sql.write(' ORDER BY $orderBy');
    if (limit != null) sql.write(' LIMIT $limit');
    final rows = await customSelect(
      sql.toString(),
      variables: query != null && query.trim().isNotEmpty
          ? [Variable.withString('%${query.trim()}%'), ...variables]
          : variables,
    ).get();
    return rows.map(songFromRow).toList();
  }

  Future<Song?> song(int id) async {
    final row = await customSelect(
      'SELECT * FROM songs WHERE id = ?',
      variables: [Variable.withInt(id)],
    ).getSingleOrNull();
    return row == null ? null : songFromRow(row);
  }

  Future<List<Song>> songsByIds(List<int> ids) async {
    if (ids.isEmpty) return const [];
    final uniqueIds = ids.toSet().toList();
    final byId = <int, Song>{};
    const chunkSize = 900;
    for (var i = 0; i < uniqueIds.length; i += chunkSize) {
      final chunk = uniqueIds.sublist(
        i,
        (i + chunkSize).clamp(0, uniqueIds.length),
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await customSelect(
        'SELECT * FROM songs WHERE id IN ($placeholders)',
        variables: chunk.map(Variable.withInt).toList(),
      ).get();
      for (final row in rows) {
        byId[row.read<int>('id')] = songFromRow(row);
      }
    }
    return [
      for (final id in ids)
        if (byId[id] != null) byId[id]!,
    ];
  }

  Future<List<String>> knownPaths() async {
    final rows = await customSelect('SELECT file_path FROM songs').get();
    return rows.map((r) => r.read<String>('file_path')).toList();
  }

  /// Returns cached size, last-scan timestamp and artwork path per file path so
  /// rescans can skip unchanged files.
  Future<Map<String, ({int sizeBytes, int dateModifiedMs, String? artworkPath})>>
      knownFileStats() async {
    final rows = await customSelect(
      'SELECT file_path, size_bytes, date_modified, artwork_path FROM songs',
    ).get();
    return {
      for (final r in rows)
        r.read<String>('file_path'): (
          sizeBytes: r.read<int>('size_bytes'),
          dateModifiedMs: r.read<int>('date_modified'),
          artworkPath: r.readNullable<String>('artwork_path'),
        ),
    };
  }

  Future<void> removeSongs(List<int> ids) async {
    if (ids.isEmpty) return;
    // Chunk below SQLite's 999 bind-parameter limit inside one transaction.
    const chunkSize = 900;
    await transaction(() async {
      for (var start = 0; start < ids.length; start += chunkSize) {
        final end = (start + chunkSize).clamp(0, ids.length);
        final chunk = ids.sublist(start, end);
        final placeholders = List.filled(chunk.length, '?').join(',');
        final variables = chunk.map(Variable.withInt).toList();
        await customUpdate(
          'DELETE FROM playlist_songs WHERE song_id IN ($placeholders)',
          variables: variables,
        );
        await customUpdate(
          'DELETE FROM songs WHERE id IN ($placeholders)',
          variables: variables,
        );
      }
    });
  }

  Future<void> updateSongArtwork(String path, String artworkPath) => customUpdate(
        'UPDATE songs SET artwork_path = ? WHERE file_path = ?',
        variables: [
          Variable.withString(artworkPath),
          Variable.withString(path),
        ],
      );

  /// Updates artwork paths for many songs in a single SQLite transaction so
  /// background artwork warming does not pay one fsync and stream tick per song.
  Future<void> updateSongsArtworkBatch(Map<String, String> pathToArtwork) async {
    if (pathToArtwork.isEmpty) return;
    await transaction(() async {
      for (final entry in pathToArtwork.entries) {
        await customUpdate(
          'UPDATE songs SET artwork_path = ? WHERE file_path = ?',
          variables: [
            Variable.withString(entry.value),
            Variable.withString(entry.key),
          ],
        );
      }
    });
  }

  Future<void> setFavorite(int id, bool favorite) => customUpdate(
        'UPDATE songs SET is_favorite = ? WHERE id = ?',
        variables: [Variable.withBool(favorite), Variable.withInt(id)],
      );

  Future<void> setFavorites(List<int> ids, bool favorite) async {
    if (ids.isEmpty) return;
    final uniqueIds = ids.toSet().toList();
    const chunkSize = 900;
    await transaction(() async {
      for (var i = 0; i < uniqueIds.length; i += chunkSize) {
        final chunk = uniqueIds.sublist(
          i,
          (i + chunkSize).clamp(0, uniqueIds.length),
        );
        final placeholders = List.filled(chunk.length, '?').join(',');
        await customUpdate(
          'UPDATE songs SET is_favorite = ? WHERE id IN ($placeholders)',
          variables: [
            Variable.withBool(favorite),
            ...chunk.map(Variable.withInt),
          ],
        );
      }
    });
  }

  Future<void> updateTags(
    int id, {
    required String title,
    required String artist,
    required String album,
    required String albumArtist,
    required String genre,
    int? year,
    int? trackNumber,
    int? discNumber,
    String? composer,
    String? releaseType,
    String? artworkPath,
    double? replayGainTrack,
    double? replayGainAlbum,
  }) =>
      customUpdate(
        '''
        UPDATE songs SET title = ?, artist = ?, album = ?, album_artist = ?,
          genre = ?, year = ?, track_number = ?, disc_number = ?, composer = ?,
          release_type = ?, artwork_path = ?, replay_gain_track = ?,
          replay_gain_album = ?
        WHERE id = ?
        ''',
        variables: [
          Variable.withString(title),
          Variable.withString(artist),
          Variable.withString(album),
          Variable.withString(albumArtist),
          Variable.withString(genre),
          Variable.withInt(year ?? 0),
          Variable.withInt(trackNumber ?? 0),
          Variable.withInt(discNumber ?? 0),
          Variable.withString(composer ?? ''),
          Variable.withString(releaseType ?? ''),
          Variable.withString(artworkPath ?? ''),
          _nullableReal(replayGainTrack),
          _nullableReal(replayGainAlbum),
          Variable.withInt(id),
        ],
      );

  Future<void> recordPlay(
    int id, {
    required Duration listened,
    required bool completed,
    DateTime? playedAt,
  }) async {
    final timestamp = (playedAt ?? DateTime.now()).millisecondsSinceEpoch;
    await customInsert(
      'INSERT INTO play_events (song_id, played_at, play_time_ms, completed) VALUES (?,?,?,?)',
      variables: [
        Variable.withInt(id),
        Variable.withInt(timestamp),
        Variable.withInt(listened.inMilliseconds),
        Variable.withBool(completed),
      ],
    );
    await customUpdate(
      '''
      UPDATE songs SET play_count = play_count + 1,
        last_played = MAX(COALESCE(last_played, 0), ?)
      WHERE id = ?
      ''',
      variables: [
        Variable.withInt(timestamp),
        Variable.withInt(id),
      ],
    );
  }

  Future<void> recordSkip(int id) => customUpdate(
        'UPDATE songs SET skip_count = skip_count + 1 WHERE id = ?',
        variables: [Variable.withInt(id)],
      );

  /// Album artists, grouped on the album-artist tag (falling back to the
  /// track artist) rather than on each credited artist (G36).
  Future<List<AlbumArtist>> albumArtists({bool includeSingles = true}) async {
    final rows = await customSelect(
      '''
      SELECT COALESCE(NULLIF(album_artist, ''), NULLIF(artist, ''), 'Unknown artist') AS name,
             COALESCE(NULLIF(album, ''), 'Unknown album') AS album_name,
             COUNT(*) AS songs,
             MAX(artwork_path) AS artwork_path
      FROM songs
      GROUP BY name, album_name
      ORDER BY name COLLATE NOCASE ASC
      ''',
    ).get();
    final byArtist = <String, ({int albums, int songs, String? artwork})>{};
    for (final row in rows) {
      final name = row.read<String>('name');
      final songs = row.read<int>('songs');
      if (!includeSingles && songs <= 1) continue;
      final previous = byArtist[name];
      byArtist[name] = (
        albums: (previous?.albums ?? 0) + 1,
        songs: (previous?.songs ?? 0) + songs,
        artwork: previous?.artwork ?? _blankToNull(row.read<String>('artwork_path')),
      );
    }
    return [
      for (final entry in byArtist.entries)
        AlbumArtist(
          name: entry.key,
          albumCount: entry.value.albums,
          songCount: entry.value.songs,
          artworkPath: entry.value.artwork,
        ),
    ];
  }

  // ---------------------------------------------------- artwork overrides --

  /// Custom artwork chosen for an album, artist or playlist (G37).
  Future<Map<String, String>> artworkOverrides() async {
    final rows = await customSelect('SELECT kind, item_key, path FROM artwork_overrides').get();
    return {
      for (final row in rows)
        '${row.read<String>('kind')}:${row.read<String>('item_key')}':
            row.read<String>('path'),
    };
  }

  Future<void> setArtworkOverride(String kind, String key, String? path) async {
    if (path == null || path.isEmpty) {
      await customUpdate(
        'DELETE FROM artwork_overrides WHERE kind = ? AND item_key = ?',
        variables: [Variable.withString(kind), Variable.withString(key)],
      );
      return;
    }
    await customInsert(
      'INSERT INTO artwork_overrides (kind, item_key, path) VALUES (?,?,?) '
      'ON CONFLICT(kind, item_key) DO UPDATE SET path = excluded.path',
      variables: [
        Variable.withString(kind),
        Variable.withString(key),
        Variable.withString(path),
      ],
    );
  }

  /// Narrow projection for scanner pruning — avoids loading every column of
  /// every song into Dart objects.
  Future<List<({int id, String path})>> songIdsAndPaths() async {
    final rows = await customSelect('SELECT id, file_path FROM songs').get();
    return [
      for (final row in rows)
        (id: row.read<int>('id'), path: row.read<String>('file_path')),
    ];
  }

  /// Distinct non-empty artwork paths referenced by library rows.
  Future<List<String>> artworkPaths() async {
    final rows = await customSelect(
      "SELECT DISTINCT artwork_path FROM songs "
      "WHERE artwork_path IS NOT NULL AND artwork_path != ''",
    ).get();
    return [for (final row in rows) row.read<String>('artwork_path')];
  }

  // ------------------------------------------------------------- aggregates --

  Future<List<Album>> albums({String? artist}) => _groupedAlbums(artist: artist);

  Future<List<Album>> _groupedAlbums({String? artist}) async {
    final rows = await customSelect(
      '''
      SELECT id,
             COALESCE(NULLIF(album, ''), 'Unknown album') AS album_name,
             COALESCE(NULLIF(album_artist, ''), NULLIF(artist, ''), 'Unknown artist') AS album_artist,
             duration_ms,
             year,
             artwork_path
      FROM songs
      ${artist == null ? '' : 'WHERE artist LIKE ? OR album_artist LIKE ?'}
      ORDER BY album_name COLLATE NOCASE ASC, album_artist, disc_number, track_number, title COLLATE NOCASE
      ''',
      variables: artist == null
          ? const []
          : [Variable.withString('%$artist%'), Variable.withString('%$artist%')],
    ).get();
    final buckets =
        <String, ({String name, String artist, int totalMs, int year, String? artwork, List<int> ids})>{};
    for (final row in rows) {
      final name = row.read<String>('album_name');
      final albumArtist = row.read<String>('album_artist');
      final key = '$name\u0000$albumArtist';
      final id = row.read<int>('id');
      final durationMs = row.read<int>('duration_ms');
      final year = row.read<int>('year');
      final artwork = _blankToNull(row.read<String>('artwork_path'));
      final prev = buckets[key];
      if (prev == null) {
        buckets[key] = (
          name: name,
          artist: albumArtist,
          totalMs: durationMs,
          year: year,
          artwork: artwork,
          ids: [id],
        );
      } else {
        prev.ids.add(id);
        buckets[key] = (
          name: name,
          artist: albumArtist,
          totalMs: prev.totalMs + durationMs,
          year: year > prev.year ? year : prev.year,
          artwork: (artwork != null &&
                  (prev.artwork == null || artwork.compareTo(prev.artwork!) > 0))
              ? artwork
              : prev.artwork,
          ids: prev.ids,
        );
      }
    }
    return [
      for (final b in buckets.values)
        Album(
          name: b.name,
          artist: b.artist,
          songCount: b.ids.length,
          duration: Duration(milliseconds: b.totalMs),
          year: b.year == 0 ? null : b.year,
          artworkPath: b.artwork,
          songIds: b.ids,
        ),
    ];
  }

  Future<List<Artist>> artists({
    TagDelimiters delimiters = const TagDelimiters(),
  }) async {
    final rows = await customSelect(
      'SELECT id, artist, album, artwork_path FROM songs',
    ).get();
    final displayByKey = <String, String>{};
    final buckets = <String, List<int>>{};
    final albumsByArtist = <String, Set<String>>{};
    final artworkByArtist = <String, String?>{};
    for (final row in rows) {
      final id = row.read<int>('id');
      final rawArtist = row.read<String>('artist');
      final album = row.read<String>('album');
      final artwork = _blankToNull(row.read<String>('artwork_path'));
      final split = splitArtists(rawArtist, delimiters: delimiters);
      final names = split.isEmpty ? const ['Unknown artist'] : split;
      for (final name in names) {
        final key = name.toLowerCase();
        displayByKey.putIfAbsent(key, () => name);
        buckets.putIfAbsent(key, () => <int>[]).add(id);
        albumsByArtist
            .putIfAbsent(key, () => <String>{})
            .add(album.isEmpty ? 'Unknown album' : album);
        artworkByArtist[key] ??= artwork;
      }
    }
    final sortedKeys = buckets.keys.toList()
      ..sort((a, b) => a.compareTo(b));
    return [
      for (final key in sortedKeys)
        Artist(
          name: displayByKey[key]!,
          songCount: buckets[key]!.length,
          albumCount: albumsByArtist[key]!.length,
          artworkPath: artworkByArtist[key],
          songIds: buckets[key]!,
        ),
    ];
  }

  /// Artists with play counts and last-played dates, used by the Artists and
  /// Forgotten artists home rows (G21).
  Future<List<ArtistWithCount>> artistsWithCounts({
    TagDelimiters delimiters = const TagDelimiters(),
  }) async {
    final rows = await customSelect(
      'SELECT artist, play_count, last_played FROM songs',
    ).get();
    final displayByKey = <String, String>{};
    final counts = <String, int>{};
    final plays = <String, int>{};
    final latest = <String, int?>{};
    for (final row in rows) {
      final rawArtist = row.read<String>('artist');
      final playCount = row.read<int>('play_count');
      final lastPlayed = row.read<int?>('last_played');
      final split = splitArtists(rawArtist, delimiters: delimiters);
      final names = split.isEmpty ? const ['Unknown artist'] : split;
      for (final name in names) {
        final key = name.toLowerCase();
        displayByKey.putIfAbsent(key, () => name);
        counts[key] = (counts[key] ?? 0) + 1;
        plays[key] = (plays[key] ?? 0) + playCount;
        final prev = latest[key];
        if (lastPlayed != null && (prev == null || lastPlayed > prev)) {
          latest[key] = lastPlayed;
        }
      }
    }
    final sortedKeys = counts.keys.toList()
      ..sort((a, b) => a.compareTo(b));
    return [
      for (final key in sortedKeys)
        ArtistWithCount(
          name: displayByKey[key]!,
          songCount: counts[key]!,
          playCount: plays[key] ?? 0,
          lastPlayed: _millisToDate(latest[key]),
        ),
    ];
  }

  Future<List<Genre>> genres({
    TagDelimiters delimiters = const TagDelimiters(),
  }) async {
    final rows = await customSelect('SELECT id, genre FROM songs').get();
    final displayByKey = <String, String>{};
    final buckets = <String, List<int>>{};
    for (final row in rows) {
      final raw = row.read<String>('genre');
      final id = row.read<int>('id');
      for (final genre in splitGenres(raw, delimiters: delimiters)) {
        final key = genre.toLowerCase();
        displayByKey.putIfAbsent(key, () => genre);
        buckets.putIfAbsent(key, () => <int>[]).add(id);
      }
    }
    final keys = buckets.keys.toList()..sort((a, b) => a.compareTo(b));
    return [
      for (final key in keys)
        Genre(
          name: displayByKey[key]!,
          songCount: buckets[key]!.length,
          songIds: buckets[key]!,
        ),
    ];
  }

  Future<Map<int, int>> playCounts({DateTime? since}) async {
    final rows = await customSelect(
      'SELECT song_id, COUNT(*) AS c FROM play_events '
      '${since == null ? '' : 'WHERE played_at >= ?'} GROUP BY song_id',
      variables: since == null
          ? const []
          : [Variable.withInt(since.millisecondsSinceEpoch)],
    ).get();
    return {for (final r in rows) r.read<int>('song_id'): r.read<int>('c')};
  }

  Future<List<ListeningEvent>> eventsSince(DateTime since) async {
    final rows = await customSelect(
      'SELECT * FROM play_events WHERE played_at >= ? ORDER BY played_at',
      variables: [Variable.withInt(since.millisecondsSinceEpoch)],
    ).get();
    return rows
        .map((r) => ListeningEvent(
              songId: r.read<int>('song_id'),
              playedAt: DateTime.fromMillisecondsSinceEpoch(r.read<int>('played_at')),
              listened: Duration(milliseconds: r.read<int>('play_time_ms')),
              completed: r.read<int>('completed') == 1,
            ))
        .toList();
  }

  /// Deletes listening events older than [olderThan] and any orphan events
  /// whose song has been removed from the library (G22).
  Future<int> pruneListeningEvents({required DateTime olderThan}) async {
    return customUpdate(
      'DELETE FROM play_events WHERE played_at < ? OR song_id NOT IN (SELECT id FROM songs)',
      variables: [Variable.withInt(olderThan.millisecondsSinceEpoch)],
      updates: const {},
    );
  }

  // ------------------------------------------------------------- playlists --

  Future<List<Playlist>> playlists() async {
    final rows = await customSelect(
      '''
      SELECT p.*, (SELECT COUNT(*) FROM playlist_songs ps WHERE ps.playlist_id = p.id) AS song_count
      FROM playlists p
      ORDER BY p.is_favorite DESC, p.updated_at DESC, p.name COLLATE NOCASE
      ''',
    ).get();
    return rows.map(playlistFromRow).toList();
  }

  Future<int> createPlaylist(String name, {String? description, bool smart = false}) {
    return customInsert(
      'INSERT INTO playlists (name, description, is_smart, created_at, updated_at) VALUES (?,?,?,?,?)',
      variables: [
        Variable.withString(name),
        Variable.withString(description ?? ''),
        Variable.withBool(smart),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
        Variable.withInt(DateTime.now().millisecondsSinceEpoch),
      ],
    );
  }

  Future<void> renamePlaylist(int id, String name) => customUpdate(
        'UPDATE playlists SET name = ?, updated_at = ? WHERE id = ?',
        variables: [
          Variable.withString(name),
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
          Variable.withInt(id),
        ],
      );

  Future<void> setPlaylistFavorite(int id, bool favorite) => customUpdate(
        'UPDATE playlists SET is_favorite = ? WHERE id = ?',
        variables: [Variable.withBool(favorite), Variable.withInt(id)],
      );

  Future<void> deletePlaylist(int id) async {
    await customUpdate(
      'DELETE FROM playlist_songs WHERE playlist_id = ?',
      variables: [Variable.withInt(id)],
    );
    await customUpdate(
      'DELETE FROM playlists WHERE id = ?',
      variables: [Variable.withInt(id)],
    );
  }

  Future<List<Song>> playlistSongs(int playlistId) async {
    final rows = await customSelect(
      'SELECT song_id FROM playlist_songs WHERE playlist_id = ? ORDER BY position',
      variables: [Variable.withInt(playlistId)],
    ).get();
    return songsByIds(rows.map((r) => r.read<int>('song_id')).toList());
  }

  Future<void> addToPlaylist(int playlistId, List<int> songIds) async {
    if (songIds.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    await transaction(() async {
      final maxRow = await customSelect(
        'SELECT COALESCE(MAX(position), 0) AS m FROM playlist_songs WHERE playlist_id = ?',
        variables: [Variable.withInt(playlistId)],
      ).getSingle();
      var position = maxRow.read<int>('m');
      for (final id in songIds) {
        position++;
        await customInsert(
          'INSERT OR IGNORE INTO playlist_songs (playlist_id, song_id, position, added_at) VALUES (?,?,?,?)',
          variables: [
            Variable.withInt(playlistId),
            Variable.withInt(id),
            Variable.withInt(position),
            Variable.withInt(now),
          ],
        );
      }
      await customUpdate(
        'UPDATE playlists SET updated_at = ? WHERE id = ?',
        variables: [
          Variable.withInt(now),
          Variable.withInt(playlistId),
        ],
      );
    });
  }

  Future<void> removeFromPlaylist(int playlistId, int songId) => customUpdate(
        'DELETE FROM playlist_songs WHERE playlist_id = ? AND song_id = ?',
        variables: [Variable.withInt(playlistId), Variable.withInt(songId)],
      );

  /// Removes duplicate songs from [playlistId], keeping the first occurrence.
  /// Returns how many rows were dropped (G33).
  Future<int> removeDuplicatePlaylistSongs(int playlistId) async {
    final rows = await customSelect(
      'SELECT id, song_id FROM playlist_songs WHERE playlist_id = ? ORDER BY position',
      variables: [Variable.withInt(playlistId)],
    ).get();
    final seen = <int>{};
    var removed = 0;
    await transaction(() async {
      for (final row in rows) {
        final songId = row.read<int>('song_id');
        if (seen.add(songId)) continue;
        await customUpdate(
          'DELETE FROM playlist_songs WHERE id = ?',
          variables: [Variable.withInt(row.read<int>('id'))],
        );
        removed++;
      }
    });
    if (removed > 0) {
      await customUpdate(
        'UPDATE playlists SET updated_at = ? WHERE id = ?',
        variables: [
          Variable.withInt(DateTime.now().millisecondsSinceEpoch),
          Variable.withInt(playlistId),
        ],
      );
    }
    return removed;
  }

  Future<void> reorderPlaylist(int playlistId, List<int> songIds) async {
    await transaction(() async {
      for (var i = 0; i < songIds.length; i++) {
        await customUpdate(
          'UPDATE playlist_songs SET position = ? WHERE playlist_id = ? AND song_id = ?',
          variables: [
            Variable.withInt(i + 1),
            Variable.withInt(playlistId),
            Variable.withInt(songIds[i]),
          ],
        );
      }
    });
  }

  // ----------------------------------------------------------------- pinned --

  Future<List<PinnedItem>> pinnedItems() async {
    final rows = await customSelect(
      'SELECT * FROM pinned_items ORDER BY position',
    ).get();
    return rows
        .map((r) => PinnedItem(
              id: r.read<int>('id'),
              type: r.read<String>('item_type'),
              itemId: r.read<String>('item_id'),
            ))
        .toList();
  }

  Future<void> pin(String type, String itemId) async {
    final maxRow = await customSelect(
      'SELECT COALESCE(MAX(position), 0) AS m FROM pinned_items',
    ).getSingle();
    await customInsert(
      'INSERT OR IGNORE INTO pinned_items (item_type, item_id, position) VALUES (?,?,?)',
      variables: [
        Variable.withString(type),
        Variable.withString(itemId),
        Variable.withInt(maxRow.read<int>('m') + 1),
      ],
    );
  }

  Future<void> unpin(String type, String itemId) => customUpdate(
        'DELETE FROM pinned_items WHERE item_type = ? AND item_id = ?',
        variables: [Variable.withString(type), Variable.withString(itemId)],
      );

  // ---------------------------------------------------------------- folder --

  Future<Map<String, bool>> folderRules() async {
    final rows = await customSelect('SELECT * FROM folder_rules').get();
    return {
      for (final r in rows)
        r.read<String>('path'): r.read<int>('blacklisted') == 1,
    };
  }

  Future<void> setFolderBlacklisted(String path, bool blacklisted) async {
    await customInsert(
      'INSERT INTO folder_rules (path, blacklisted) VALUES (?,?) '
      'ON CONFLICT(path) DO UPDATE SET blacklisted = excluded.blacklisted',
      variables: [Variable.withString(path), Variable.withBool(blacklisted)],
    );
  }

  Future<Set<String>> blacklistedFolders() async {
    final rows = await customSelect(
      'SELECT path FROM folder_rules WHERE blacklisted = 1',
    ).get();
    return rows.map((r) => r.read<String>('path')).toSet();
  }

  Future<void> removeSongsUnderFolder(String folderPath) async {
    final norm = p.normalize(folderPath);
    final rows = await customSelect('SELECT id, file_path FROM songs').get();
    final ids = <int>[];
    for (final row in rows) {
      final filePath = row.read<String>('file_path');
      final dir = p.normalize(p.dirname(filePath));
      if (dir == norm || dir.startsWith('$norm${Platform.pathSeparator}')) {
        ids.add(row.read<int>('id'));
      }
    }
    await removeSongs(ids);
  }

  Future<void> setSongBlacklisted(String path, bool blacklisted) async {
    await customInsert(
      'INSERT INTO song_rules (path, blacklisted) VALUES (?,?) '
      'ON CONFLICT(path) DO UPDATE SET blacklisted = excluded.blacklisted',
      variables: [Variable.withString(path), Variable.withBool(blacklisted)],
    );
  }

  Future<void> setSongsBlacklisted(List<String> paths, bool blacklisted) async {
    if (paths.isEmpty) return;
    final uniquePaths = paths.toSet().toList();
    await transaction(() async {
      for (final path in uniquePaths) {
        await customInsert(
          'INSERT INTO song_rules (path, blacklisted) VALUES (?,?) '
          'ON CONFLICT(path) DO UPDATE SET blacklisted = excluded.blacklisted',
          variables: [Variable.withString(path), Variable.withBool(blacklisted)],
        );
      }
    });
  }

  Future<Set<String>> blacklistedSongs() async {
    final rows = await customSelect(
      'SELECT path FROM song_rules WHERE blacklisted = 1',
    ).get();
    return rows.map((r) => r.read<String>('path')).toSet();
  }

  Future<void> removeSongsByPath(String path) => removeSongsByPaths([path]);

  Future<void> removeSongsByPaths(List<String> paths) async {
    if (paths.isEmpty) return;
    final uniquePaths = paths.toSet().toList();
    final ids = <int>[];
    const chunkSize = 900;
    for (var i = 0; i < uniquePaths.length; i += chunkSize) {
      final chunk = uniquePaths.sublist(
        i,
        (i + chunkSize).clamp(0, uniquePaths.length),
      );
      final placeholders = List.filled(chunk.length, '?').join(',');
      final rows = await customSelect(
        'SELECT id FROM songs WHERE file_path IN ($placeholders)',
        variables: chunk.map(Variable.withString).toList(),
      ).get();
      for (final r in rows) {
        ids.add(r.read<int>('id'));
      }
    }
    await removeSongs(ids);
  }

  // ------------------------------------------------------------- utilities --

  Future<int> songCount() async {
    final row = await customSelect('SELECT COUNT(*) AS c FROM songs').getSingle();
    return row.read<int>('c');
  }

  Future<void> clearSongs() => customStatement('DELETE FROM songs');

  Future<void> execStats(String sql, [List<Variable<Object>> variables = const []]) =>
      customSelect(sql, variables: variables).get();
}

/// Everything needed to insert or update a scanned file.
class SongDraft {
  const SongDraft({
    required this.path,
    required this.title,
    this.artist,
    this.albumArtist,
    this.album,
    this.genre,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.composer,
    this.releaseType,
    this.duration,
    this.sizeBytes,
    this.bitrate,
    this.sampleRate,
    this.channels,
    this.format,
    this.artworkPath,
    this.replayGainTrack,
    this.replayGainAlbum,
  });

  final String path;
  final String title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final String? composer;
  final String? releaseType;
  final Duration? duration;
  final int? sizeBytes;
  final int? bitrate;
  final int? sampleRate;
  final int? channels;
  final String? format;
  final String? artworkPath;
  final double? replayGainTrack;
  final double? replayGainAlbum;
}

/// An artist grouped by the album-artist tag (G36).
class AlbumArtist {
  const AlbumArtist({
    required this.name,
    required this.albumCount,
    required this.songCount,
    this.artworkPath,
  });

  final String name;
  final int albumCount;
  final int songCount;
  final String? artworkPath;
}

class PinnedItem {
  const PinnedItem({required this.id, required this.type, required this.itemId});
  final int id;
  final String type;
  final String itemId;
}

class ListeningEvent {
  const ListeningEvent({
    required this.songId,
    required this.playedAt,
    required this.listened,
    required this.completed,
  });
  final int songId;
  final DateTime playedAt;
  final Duration listened;
  final bool completed;
}

/// Maps a raw `songs` row onto the shared [Song] model.
Song songFromRow(QueryRow row) {
  final ms = row.read<int?>('duration_ms') ?? 0;
  return Song(
    id: row.read<int>('id'),
    path: row.read<String>('file_path'),
    title: row.read<String>('title'),
    artist: _blankToNull(row.read<String?>('artist')),
    albumArtist: _blankToNull(row.read<String?>('album_artist')),
    album: _blankToNull(row.read<String?>('album')),
    genre: _blankToNull(row.read<String?>('genre')),
    composer: _blankToNull(row.read<String?>('composer')),
    releaseType: _blankToNull(row.read<String?>('release_type')),
    year: _zeroToNull(row.read<int?>('year')),
    trackNumber: _zeroToNull(row.read<int?>('track_number')),
    discNumber: _zeroToNull(row.read<int?>('disc_number')),
    duration: Duration(milliseconds: ms),
    sizeBytes: _zeroToNull(row.read<int?>('size_bytes')),
    bitrate: _zeroToNull(row.read<int?>('bitrate')),
    sampleRate: _zeroToNull(row.read<int?>('sample_rate')),
    channels: _zeroToNull(row.read<int?>('channels')),
    format: _blankToNull(row.read<String?>('format')),
    artworkPath: _blankToNull(row.read<String?>('artwork_path')),
    replayGainTrack: row.read<double?>('replay_gain_track'),
    replayGainAlbum: row.read<double?>('replay_gain_album'),
    isFavorite: (row.read<int?>('is_favorite') ?? 0) == 1,
    playCount: row.read<int?>('play_count') ?? 0,
    skipCount: row.read<int?>('skip_count') ?? 0,
    lastPlayed: _millisToDate(row.read<int?>('last_played')),
    dateAdded: _millisToDate(row.read<int?>('date_added')),
  );
}

Playlist playlistFromRow(QueryRow row) => Playlist(
      id: row.read<int>('id'),
      name: row.read<String>('name'),
      description: _blankToNull(row.read<String?>('description')),
      isSmart: (row.read<int?>('is_smart') ?? 0) == 1,
      isFavorite: (row.read<int?>('is_favorite') ?? 0) == 1,
      songCount: row.read<int?>('song_count') ?? 0,
      updatedAt: _millisToDate(row.read<int?>('updated_at')),
    );

String? _blankToNull(String? value) =>
    value == null || value.trim().isEmpty ? null : value.trim();

int? _zeroToNull(int? value) => value == null || value == 0 ? null : value;

Variable<Object> _nullableReal(double? value) =>
    value == null ? const Variable(null) : Variable.withReal(value);

DateTime? _millisToDate(int? millis) => millis == null || millis == 0
    ? null
    : DateTime.fromMillisecondsSinceEpoch(millis);
