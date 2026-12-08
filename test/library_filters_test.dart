import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/features/library/data/library_filters.dart';
import 'package:sayuri/features/player/data/equalizer_filters.dart';
import 'package:sayuri/features/player/data/replay_gain.dart';

Song song({
  int id = 1,
  String title = 'Song',
  String artist = 'Artist',
  String album = 'Album',
  Duration duration = const Duration(minutes: 3),
  String? artwork,
  double? trackGain,
  DateTime? lastPlayed,
  int playCount = 0,
}) =>
    Song(
      id: id,
      path: '/music/$title.mp3',
      title: title,
      artist: artist,
      album: album,
      duration: duration,
      artworkPath: artwork,
      replayGainTrack: trackGain,
      lastPlayed: lastPlayed,
      playCount: playCount,
    );

void main() {
  group('duration filter (G35)', () {
    final filter = DurationFilter(
      min: const Duration(seconds: 30),
      max: const Duration(minutes: 20),
    );

    test('keeps songs inside the window and unknown durations', () {
      expect(filter.allows(song(duration: const Duration(minutes: 3))), isTrue);
      expect(filter.allows(song(duration: const Duration(seconds: 5))), isFalse);
      expect(filter.allows(song(duration: const Duration(minutes: 45))), isFalse);
      expect(filter.allows(song(duration: Duration.zero)), isTrue);
    });

    test('an inactive filter returns the list untouched', () {
      const off = DurationFilter();
      final songs = [song(), song(id: 2, duration: const Duration(seconds: 2))];
      expect(off.isActive, isFalse);
      expect(off.apply(songs), same(songs));
    });

    test('reads the persisted bounds', () {
      final settings = AppSettings()
          .copyWith(minDurationMs: 60000, maxDurationMs: 600000);
      final fromSettings = DurationFilter.fromSettings(settings);
      expect(fromSettings.min, const Duration(minutes: 1));
      expect(fromSettings.max, const Duration(minutes: 10));
    });
  });

  group('singles (G36)', () {
    final albums = [
      const Album(
        name: 'LP',
        artist: 'A',
        songCount: 8,
        duration: Duration(minutes: 40),
      ),
      const Album(
        name: 'Single',
        artist: 'B',
        songCount: 1,
        duration: Duration(minutes: 3),
      ),
    ];

    test('are filtered out unless included', () {
      expect(filterSingles(albums, includeSingles: true), albums);
      expect(
        filterSingles(albums, includeSingles: false).map((a) => a.name),
        ['LP'],
      );
    });
  });

  group('artwork overrides (G37)', () {
    const album = Album(
      name: 'LP',
      artist: 'A',
      songCount: 8,
      duration: Duration(minutes: 40),
      artworkPath: '/scanned.jpg',
    );
    const artist = Artist(name: 'A', songCount: 8, albumCount: 1);

    test('replace the scanned cover for albums and artists', () {
      final overrides = {
        ArtworkKeys.album(album): '/override.jpg',
        ArtworkKeys.artist(artist): '/artist.jpg',
      };
      expect(applyAlbumArtwork([album], overrides).single.artworkPath,
          '/override.jpg');
      expect(applyArtistArtwork([artist], overrides).single.artworkPath,
          '/artist.jpg');
    });

    test('leave items without an override alone', () {
      expect(applyAlbumArtwork([album], const {}).single.artworkPath,
          '/scanned.jpg');
    });
  });

  group('settings round trip', () {
    test('keeps every G-series field', () {
      final settings = AppSettings(
        localeCode: 'hi',
        lockPitchToSpeed: true,
        replayGainPreampMissingDb: -6,
        volumeBoostDb: 3,
        reverbPreset: ReverbPreset.hall,
        keepShuffle: true,
        autoPlayOnHeadset: true,
        miniPlayerExtraControls: true,
        lockscreenArtwork: false,
        lockscreenBlur: true,
        minDurationMs: 30000,
        maxDurationMs: 900000,
        includeSingles: false,
        recentlyAddedCutoff: LibraryCutOff.thisWeek,
        recentlyPlayedCutoff: LibraryCutOff.today,
        metadataDownloadMode: MetadataDownloadMode.onlyWifi,
        useMediaStoreArtwork: false,
        themeMode: ThemeMode.dark,
      );
      final restored = AppSettings.fromJson(settings.toJson());
      expect(restored.localeCode, 'hi');
      expect(restored.lockPitchToSpeed, isTrue);
      expect(restored.replayGainPreampMissingDb, -6);
      expect(restored.volumeBoostDb, 3);
      expect(restored.reverbPreset, ReverbPreset.hall);
      expect(restored.keepShuffle, isTrue);
      expect(restored.autoPlayOnHeadset, isTrue);
      expect(restored.miniPlayerExtraControls, isTrue);
      expect(restored.lockscreenArtwork, isFalse);
      expect(restored.lockscreenBlur, isTrue);
      expect(restored.minDurationMs, 30000);
      expect(restored.maxDurationMs, 900000);
      expect(restored.includeSingles, isFalse);
      expect(restored.recentlyAddedCutoff, LibraryCutOff.thisWeek);
      expect(restored.recentlyPlayedCutoff, LibraryCutOff.today);
      expect(restored.metadataDownloadMode, MetadataDownloadMode.onlyWifi);
      expect(restored.autoDownloadMetadata, isTrue);
      expect(restored.useMediaStoreArtwork, isFalse);
      expect(restored.themeMode, ThemeMode.dark);
    });
  });

  group('library cut-offs (G46)', () {
    test('match Oto\'s five CutOff values and their day windows', () {
      expect(LibraryCutOff.values.map((c) => c.label), [
        'Today',
        'This week',
        'This month',
        'Past three months',
        'Past year',
      ]);
      expect(
        LibraryCutOff.values.map((c) => c.days),
        [1, 7, 30, 90, 365],
      );
    });

    test('an old day-count backup upgrades to the nearest cut-off', () {
      final restored = AppSettings.fromJson({
        'recentlyAddedDays': 90,
        'recentlyPlayedDays': 7,
      });
      expect(restored.recentlyAddedCutoff, LibraryCutOff.pastThreeMonths);
      expect(restored.recentlyPlayedCutoff, LibraryCutOff.thisWeek);
    });
  });

  group('metadata download mode (G44)', () {
    test('the default matches Oto: Always', () {
      final settings = AppSettings();
      expect(settings.metadataDownloadMode, MetadataDownloadMode.always);
      expect(settings.autoDownloadMetadata, isTrue);
      expect(
        AppSettings(metadataDownloadMode: MetadataDownloadMode.never)
            .autoDownloadMetadata,
        isFalse,
      );
    });

    test('a legacy backup boolean upgrades without changing behaviour', () {
      expect(
        AppSettings.fromJson({'autoDownloadMetadata': true})
            .metadataDownloadMode,
        MetadataDownloadMode.always,
      );
      expect(
        AppSettings.fromJson({'autoDownloadMetadata': false})
            .metadataDownloadMode,
        MetadataDownloadMode.never,
      );
    });

    test('only-Wi-Fi survives a round trip', () {
      final restored = AppSettings.fromJson(
        AppSettings(metadataDownloadMode: MetadataDownloadMode.onlyWifi)
            .toJson(),
      );
      expect(restored.metadataDownloadMode, MetadataDownloadMode.onlyWifi);
    });
  });

  group('ReplayGain preamp for missing data (G41)', () {
    test('uses the separate preamp when a song has no gain tag', () {
      final untagged = song();
      expect(
        ReplayGain.gainDb(
          untagged,
          mode: ReplayGainMode.track,
          preampDb: 6,
          preampWhenMissingDb: -3,
        ),
        -3,
      );
    });

    test('still prefers the tag when it exists', () {
      final tagged = song(trackGain: 2);
      expect(
        ReplayGain.gainDb(
          tagged,
          mode: ReplayGainMode.track,
          preampDb: 1,
          preampWhenMissingDb: -3,
        ),
        3,
      );
    });
  });

  group('equalizer extras (G47)', () {
    test('reverb and boost extend the filter chain with a limiter last', () {
      const config = EqualizerConfig(
        enabled: true,
        volumeBoostDb: 4,
        reverb: ReverbPreset.room,
      );
      final chain = config.audioFilterChain();
      expect(chain, isNotNull);
      expect(chain, contains('aecho'));
      expect(chain, contains('volume='));
      expect(chain!.split(',').last, startsWith('alimiter'));
    });

    test('a plain chain has no limiter', () {
      const config = EqualizerConfig(enabled: true);
      expect(config.audioFilterChain(), isNot(contains('alimiter')));
    });
  });
}
