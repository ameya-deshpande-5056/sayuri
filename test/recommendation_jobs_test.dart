import 'package:drift/drift.dart' show Variable;
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/home/data/recommendation_jobs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('discoverListeningModes groups plays into time-of-day modes', () {
    final songs = [
      const Song(
        id: 1,
        path: '/a.mp3',
        title: 'Dawn',
        artist: 'A',
        album: 'X',
        duration: Duration(minutes: 3),
      ),
      const Song(
        id: 2,
        path: '/b.mp3',
        title: 'Midnight',
        artist: 'B',
        album: 'Y',
        duration: Duration(minutes: 4),
      ),
    ];
    final events = [
      ListeningEvent(
        songId: 1,
        playedAt: DateTime(2026, 12, 1, 8, 30),
        listened: const Duration(minutes: 3),
        completed: true,
      ),
      ListeningEvent(
        songId: 1,
        playedAt: DateTime(2026, 12, 2, 9, 15),
        listened: const Duration(minutes: 3),
        completed: true,
      ),
      ListeningEvent(
        songId: 2,
        playedAt: DateTime(2026, 12, 2, 23, 45),
        listened: const Duration(minutes: 4),
        completed: true,
      ),
      // Single afternoon play should be filtered out by minPlaysPerMode = 2.
      ListeningEvent(
        songId: 2,
        playedAt: DateTime(2026, 12, 2, 14, 0),
        listened: const Duration(minutes: 4),
        completed: true,
      ),
    ];

    final modes = discoverListeningModes(songs, events);
    expect(modes.length, 1);
    expect(modes.first.id, 'morning');
    expect(modes.first.title, 'Morning focus');
    expect(modes.first.songIds, [1]);
    expect(modes.first.playCount, 2);
  });

  test('runRecommendationMaintenance prunes old/orphan events and caches snapshot', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    final songId = await db.upsertSong(
      const SongDraft(
        path: '/music/song1.mp3',
        title: 'Song 1',
        artist: 'Artist 1',
        album: 'Album 1',
        duration: Duration(minutes: 3),
      ),
    );
    final now = DateTime(2026, 12, 7, 12, 0);
    // Insert one recent event, one expired event (>180 days), and one orphan event.
    await db.customInsert(
      'INSERT INTO play_events (song_id, played_at, play_time_ms, completed) VALUES (?, ?, ?, ?)',
      variables: [
        for (final v in [songId, now.subtract(const Duration(days: 2)).millisecondsSinceEpoch, 120000, 1])
          Variable(v),
      ],
    );
    await db.customInsert(
      'INSERT INTO play_events (song_id, played_at, play_time_ms, completed) VALUES (?, ?, ?, ?)',
      variables: [
        for (final v in [songId, now.subtract(const Duration(days: 200)).millisecondsSinceEpoch, 120000, 1])
          Variable(v),
      ],
    );
    await db.customInsert(
      'INSERT INTO play_events (song_id, played_at, play_time_ms, completed) VALUES (?, ?, ?, ?)',
      variables: [
        for (final v in [9999, now.subtract(const Duration(days: 1)).millisecondsSinceEpoch, 120000, 1])
          Variable(v),
      ],
    );

    final snapshot = await runRecommendationMaintenance(
      database: db,
      preferences: prefs,
      now: now,
    );

    expect(snapshot, isNotNull);
    expect(snapshot!.prunedEvents, 2);
    expect(snapshot.topArtistAffinity.containsKey('Artist 1'), isTrue);

    final remaining = await db.eventsSince(DateTime.fromMillisecondsSinceEpoch(0));
    expect(remaining.length, 1);
    expect(remaining.first.songId, songId);

    // Calling again inside the 24h interval returns the cached snapshot without re-running.
    final cached = await runRecommendationMaintenance(
      database: db,
      preferences: prefs,
      now: now.add(const Duration(hours: 2)),
    );
    expect(cached?.generatedAt, now);
    expect(cached?.prunedEvents, 2);
  });
}
