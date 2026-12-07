import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sqlite3/sqlite3.dart';

/// A database in the shape the first release actually shipped, so the upgrade
/// is exercised against real installed libraries (G23).
void _buildV1(String path) {
  final legacy = sqlite3.open(path);
  for (final statement in SayuriDatabase.schemaV1) {
    legacy.execute(statement);
  }
  legacy.execute('PRAGMA user_version = 1');
  legacy.execute(
    "INSERT INTO songs (file_path, title, duration_ms) "
    "VALUES ('/music/A.mp3', 'A', 1000)",
  );
  legacy.execute(
    "INSERT INTO play_events (song_id, played_at, play_time_ms) VALUES (1, 10, 500)",
  );
  legacy.execute("INSERT INTO playlists (name) VALUES ('Rock')");
  legacy.execute(
    "INSERT INTO playlist_songs (playlist_id, song_id, position) VALUES (1, 1, 0)",
  );
  legacy.dispose();
}

void main() {
  test('a v1 library upgrades in place and keeps its rows', () async {
    final dir = Directory.systemTemp.createTempSync('sayuri_migration');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'v1.sqlite'));
    _buildV1(file.path);

    final db = SayuriDatabase(NativeDatabase(file));
    addTearDown(db.close);
    // Opening runs the pending migration before answering the first query.
    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data['user_version'], 2);

    final songs = await db
        .customSelect(
          "SELECT title, duration_ms FROM songs WHERE file_path = '/music/A.mp3'",
        )
        .getSingle();
    expect(songs.data['title'], 'A');
    expect(songs.data['duration_ms'], 1000);

    final events = await db
        .customSelect('SELECT COUNT(*) AS c FROM play_events')
        .getSingle();
    expect(events.data['c'], 1);
    final playlist = await db
        .customSelect('SELECT COUNT(*) AS c FROM playlist_songs')
        .getSingle();
    expect(playlist.data['c'], 1);

    final indexes = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
        .get();
    final names = indexes.map((row) => row.data['name']).toSet();
    expect(names, contains('idx_events_song'));
    expect(names, contains('idx_playlist_songs_song'));
  });

  test('a fresh library starts at version 2 with the indexes', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    await db.customSelect('SELECT 1').get();

    final version = await db.customSelect('PRAGMA user_version').getSingle();
    expect(version.data['user_version'], 2);

    final indexes = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'index'")
        .get();
    final names = indexes.map((row) => row.data['name']).toSet();
    for (final index in const [
      'idx_songs_artist',
      'idx_songs_last_played',
      'idx_events_time',
      'idx_events_song',
      'idx_playlist_songs_song',
    ]) {
      expect(names, contains(index));
    }
  });
}
