import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';

void main() {
  test('ingestMediaStoreEntries filters, batch-upserts, and prunes', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    final tempDir = await Directory.systemTemp.createTemp('sayuri_ms_test_');
    addTearDown(() => tempDir.delete(recursive: true));

    final musicRoot = p.join(tempDir.path, 'Music');
    final hiddenDir = p.join(musicRoot, '.hidden');
    final blockedDir = p.join(musicRoot, 'Blocked');
    final otherRoot = p.join(tempDir.path, 'Other');

    final song1 = p.join(musicRoot, '01 - Track One.flac');
    final song2 = p.join(musicRoot, 'Track Two.mp3');
    final hiddenSong = p.join(hiddenDir, 'secret.mp3');
    final blockedSong = p.join(blockedDir, 'nope.mp3');
    final excludedSong = p.join(musicRoot, 'skip.mp3');
    final outsideSong = p.join(otherRoot, 'outside.mp3');
    final nonAudio = p.join(musicRoot, 'notes.txt');

    final scanner = MediaScanner(database: db, probeDurations: false);
    final result = await scanner.ingestMediaStoreEntries(
      [
        {
          'path': song1,
          'title': '01 - Track One',
          'artist': 'Artist A',
          'albumArtist': 'Artist A',
          'album': 'Album X',
          'genre': 'Electronic',
          'year': 2024,
          'trackNumber': 1,
          'discNumber': 1,
          'durationMs': 185000,
          'sizeBytes': 1234567,
          'bitrate': 900,
          'dateModifiedMs': 1700000000000,
          'artworkPath': null,
        },
        {
          'path': song2,
          'title': 'Track Two',
          'artist': null,
          'albumArtist': null,
          'album': null,
          'durationMs': 120000,
          'sizeBytes': 500000,
          'dateModifiedMs': 1700000000000,
        },
        {'path': hiddenSong, 'title': 'Secret', 'durationMs': 10000},
        {'path': blockedSong, 'title': 'Blocked', 'durationMs': 10000},
        {'path': excludedSong, 'title': 'Skip', 'durationMs': 10000},
        {'path': outsideSong, 'title': 'Outside', 'durationMs': 10000},
        {'path': nonAudio, 'title': 'Notes', 'durationMs': 10000},
      ],
      roots: [musicRoot],
      excluded: {blockedDir},
      excludedSongs: {excludedSong},
    );

    expect(result.added, 2);
    expect(result.updated, 0);
    expect(result.removed, 0);

    final songs = await db.songs();
    expect(songs.map((s) => s.path), unorderedEquals([song1, song2]));
    final first = songs.firstWhere((s) => s.path == song1);
    expect(first.title, 'Track One');
    expect(first.artist, 'Artist A');
    expect(first.album, 'Album X');
    expect(first.duration, const Duration(milliseconds: 185000));
    expect(first.trackNumber, 1);
    expect(first.discNumber, 1);

    // Rescanning with only song1 removes song2 and skips unchanged song1.
    final second = await scanner.ingestMediaStoreEntries(
      [
        {
          'path': song1,
          'title': '01 - Track One',
          'artist': 'Artist A',
          'albumArtist': 'Artist A',
          'album': 'Album X',
          'durationMs': 185000,
          'sizeBytes': 1234567,
          'dateModifiedMs': 1700000000000,
          'artworkPath': null,
        },
      ],
      roots: [musicRoot],
    );
    expect(second.added, 0);
    expect(second.updated, 1);
    expect(second.removed, 1);
    expect((await db.songs()).map((s) => s.path), [song1]);
  });
}
