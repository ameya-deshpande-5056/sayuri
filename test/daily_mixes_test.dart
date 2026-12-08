import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/home/data/recommendations.dart';

Song song(int id, String artist, {DateTime? lastPlayed, int playCount = 0}) =>
    Song(
      id: id,
      path: '/music/$id.mp3',
      title: 'Song $id',
      artist: artist,
      album: 'Album $id',
      duration: const Duration(minutes: 3),
      lastPlayed: lastPlayed,
      playCount: playCount,
    );

void main() {
  final songs = [
    for (var i = 1; i <= 8; i++)
      song(i, 'Artist $i',
          lastPlayed: DateTime(2026, 12, i), playCount: i * 2),
  ];

  RecommendationEngine engineAt(DateTime now) => RecommendationEngine(
        songs: songs,
        events: [
          for (final s in songs)
            ListeningEvent(
              songId: s.id,
              playedAt: DateTime(2026, 12, 1, 12),
              listened: const Duration(minutes: 3),
              completed: true,
            ),
        ],
        now: now,
      );

  test('daily mixes use Oto labels and cap at six', () {
    final mixes = engineAt(DateTime(2026, 12, 7, 12)).dailyMixes();
    expect(mixes.length, lessThanOrEqualTo(6));
    expect(mixes.first.title, 'Daily Mix One');
    expect(mixes.every((m) => m.songs.isNotEmpty), isTrue);
    for (var i = 0; i < mixes.length; i++) {
      expect(mixes[i].title, 'Daily Mix ${RecommendationEngine.dailyMixNames[i]}');
      expect(mixes[i].subtitle, 'From your routines');
    }
  });

  test('the time-of-day mix follows Oto thresholds and labels', () {
    // Oto: 5 ≤ h < 12 morning, 12 ≤ h < 17 afternoon, 17 ≤ h < 22 evening,
    // otherwise late night (SongsListFragment).
    for (final hour in [5, 11]) {
      final mix = engineAt(DateTime(2026, 12, 7, hour)).timeOfDayMix()!;
      expect(mix.title, 'Morning Mix');
      expect(mix.subtitle, 'For this hour');
    }
    for (final hour in [12, 16]) {
      expect(engineAt(DateTime(2026, 12, 7, hour)).timeOfDayMix()!.title,
          'Afternoon Mix');
    }
    for (final hour in [17, 21]) {
      expect(engineAt(DateTime(2026, 12, 7, hour)).timeOfDayMix()!.title,
          'Evening Mix');
    }
    for (final hour in [22, 0, 4]) {
      expect(engineAt(DateTime(2026, 12, 7, hour)).timeOfDayMix()!.title,
          'Late Night Mix');
    }
  });

  test('For You Now and Rediscover match Oto labels', () {
    final engine = engineAt(DateTime(2026, 12, 7, 8));
    expect(engine.forYouNowMix()!.title, 'For You Now');
    expect(engine.forYouNowMix()!.subtitle, 'Tuned to right now');
    expect(engine.rediscoverMix()!.title, 'Rediscover');
    expect(engine.rediscoverMix()!.subtitle, 'From your past');
  });

  test('allMixes orders For You Now, Rediscover, the hourly mix, then dailies',
      () {
    final mixes = engineAt(DateTime(2026, 12, 7, 8)).allMixes();
    expect(mixes[0].title, 'For You Now');
    expect(mixes[1].title, 'Rediscover');
    expect(mixes[2].title, 'Morning Mix');
    expect(mixes[3].title, 'Daily Mix One');
  });

  test('an empty library has no mixes at all', () {
    final empty = RecommendationEngine(
      songs: const [],
      events: const [],
      now: DateTime(2026, 12, 7, 8),
    );
    expect(empty.timeOfDayMix(), isNull);
  });
}
