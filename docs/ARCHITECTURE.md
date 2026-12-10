# Sayuri architecture

Sayuri is a Flutter application with a thin native layer for Android. Every
playback surface converges on one `PlayerController`; there is no second decoder
in native code.

## Layers

```
core/            cross-cutting models, database, settings, router, theme, widgets
features/<name>/data/         pure Dart logic and repositories
features/<name>/presentation/ screens and widgets
android/…/kotlin/             OS surfaces: MediaBrowserService, widget, bridge
```

State lives in Riverpod providers beside each feature; the player is a
`StateNotifier`. Data is read from the Drift database, which is declared as raw
SQL to keep every query auditable in one file.

## Startup

`lib/main.dart`

1. `WidgetsFlutterBinding.ensureInitialized()` and bounds Flutter's decoded `imageCache` (`250` items / `64 MiB`) for low-end RAM budgets.
2. `MediaKit.ensureInitialized()` — loads libmpv/FFmpeg before any engine.
3. Edge-to-edge system bars on Android/iOS.
4. Opens `SharedPreferences` and `SayuriDatabase` (app support directory,
   `sayuri.sqlite`).
5. `ProviderScope` overrides `sharedPreferencesProvider`, `databaseProvider`.
6. `SayuriApp` watches `settingsProvider`, starts `backupSchedulerProvider` and
   `nativeMediaSessionProvider`, then mounts `MaterialApp.router`.

## Library scan

`features/library/data/media_scanner.dart` & `android/…/MediaStoreScanner.kt`

- **Android fast path:** `MediaStoreScanner` issues a single indexed `ContentResolver` query (`is_music != 0 AND title != ''` and `MIME_TYPE NOT LIKE 'video/%'`), skips synchronous thumbnail decoding during the scan, and commits all new/changed `SongDraft`s in one SQLite transaction. Uncached album covers are resolved lazily in the background via `resolveArtworkAsync` (`2–4` worker threads).
- **Desktop / fallback path:** Walks the configured folders, skips excluded folders, filters out video containers via `AudioFormat.isSupportedAudioFile` (extension + 64-byte magic-byte check), and parses tags concurrently across a `2–4` worker isolate pool (`chunkSize = 32`), caching content-keyed artwork (`<= 640 px`) and probing durations with `DurationProbe`.
- **Delta & stats safety:** `startup_scan.dart` triggers a fast incremental delta sync on launch (`15 s` cooldown), skipping UI rebuilds when `ScanResult.changed` is false. `songs.file_path` is unique, so rescans update metadata in place without touching `play_count`, `last_played`, `is_favorite`, or `play_events`; `_prune` skips unreachable/unmounted roots and `removeSongs` chunks deletes into `<= 900` bind parameters.

The database (`core/database/sayuri_database.dart`, schema v4, raw SQL) holds
`songs`, `playlists`, `playlist_songs`, `play_events`, `pinned_items`,
`impressions` (home recommendations), `artwork_overrides`, and `folder_rules`,
with indexes on artist, album, genre and last played. WAL and foreign keys are
enabled on open.

## Playback

```
UI / Android surfaces
        │ commands + state
        ▼
PlayerController (StateNotifier)  ──►  PlayQueue (repeat/shuffle/history)
        │
        ├─► AudioEngine (interface)
        │     ├─ MediaKitEngine  → media_kit Player → libmpv/FFmpeg   (default)
        │     └─ SystemAudioEngine → just_audio                      (fallback)
        │
        └─► DSP before/while playing
              ReplayGain volume + preamp
              Equalizer af chain (equalizer_filters.dart)
              speed / pitch
              dual-deck crossfade (crossfade.dart + second engine)
```

- The engine is created lazily; when the universal engine fails to open a file,
  the controller falls back to the system engine and reports why.
- EQ, bass boost and virtualizer are built into a single mpv `af` graph and
  applied through `setEqualizer`, so the UI values reach the decoder.
  `SystemAudioEngine.setEqualizer` is a documented no-op (the platform decoder
  has no filter hook).
- Crossfade overlaps two engines with equal-power amplitude curves; the incoming
  deck is prepared near the end of the current song, faded in while the current
  fades out, then promoted to the primary engine.
- ReplayGain is applied as a volume factor with the configured preamp.
- The sleep timer fades out, optionally finishes the track and stops.

## Android surfaces

```
Flutter NativeMediaSession  ──MethodChannel 'com.sayuri/playback'──►  MainActivity
        ▲  state / library                                    │  state?/library?
        └────────────── commands ──────────────────────────────┤
                                                              ▼
                                                    PlaybackBridge
                                                    ├─ PlaybackService
                                                    │   MediaSessionCompat
                                                    │   media notification
                                                    │   MediaBrowserServiceCompat (Auto/Wear)
                                                    └─ SayuriWidgetProvider
                                                        RemoteViews + buttons
```

- Dart pushes title/artist/album/duration/position/playing to Kotlin, which
  builds `MediaMetadataCompat` and `PlaybackStateCompat`.
- Kotlin forwards play/pause/next/previous/seek/play-id commands back to
  `PlayerController`; it never plays audio itself.
- `PlaybackService.onLoadChildren` asks Flutter for the library (first 500 songs)
  and returns them as browsable `MediaItem`s.
- The widget reads the latest state/metadata and sends broadcast actions to the
  provider, which forwards them to `PlaybackBridge`.

## Chromecast

`features/cast/`

- `CastMediaServer` serves exactly one file over HTTP with byte ranges on the
  LAN, so the receiver can stream and seek the file the phone has open.
- `CastController` initialises `flutter_chrome_cast`, discovers devices,
  connects, loads the current song with `GoogleCastMusicMediaMetadata`, and
  mirrors the remote player state into the UI. Disconnecting stops the server
  and resumes the phone player.
- The cast button lives in the now-playing top bar and opens a device/controls
  sheet.

## Lyrics and metadata

- `features/lyrics/data/lrc.dart` parses synced `.lrc` (time tags and metadata)
  and detects whether a file is synced.
- `LyricsFileStore` writes/removes sidecar files next to songs; the lyrics
  editor edits them in-app.
- `lyrics_providers.dart` queries LRCLIB, NetEase and Kugou with timeouts;
  failures fall back to no result instead of blocking playback.
- `metadata_providers.dart` queries iTunes, Deezer, MusicBrainz and Cover Art
  Archive, with an optional Last.fm key, and merges results. Provider failures
  are isolated.

## Tags

`features/tags/data/tag_io.dart`

- Read: ID3v1, ID3v2.3/2.4 (including APIC artwork and TXXX), FLAC Vorbis
  comments + picture, Ogg/Opus comments + picture, RIFF/INFO.
- Write: ID3v2.4 (MP3), FLAC (rebuild metadata blocks) and Ogg/Opus (rebuild
  pages with new CRC), including artwork; `VorbisTagWriter` implements the
  FLAC/Ogg formats and is round-trip tested with real ffmpeg/ffprobe.
- M4A/MP4 (`ilst`) atoms and embedded lyric frames (`USLT`/`SYLT`, Vorbis
  `LYRICS`, MP4 `©lyr`) are also read and written (see [STATUS.md](STATUS.md)).

## Backup

- `BackupService` writes a versioned (`backupVersion = 1`) JSON bundle:
  settings, playlists (with song paths), pinned items, play events, favourites.
  Restore validates the format before replacing state.
- `scheduled_backup.dart` registers a 6-hour WorkManager job on Android and a
  30-minute desktop timer; the schedule itself is pure
  (`backup_schedule.dart`) and unit-tested. Manual backups also record
  `sayuri.backup.last` so the next window is computed from real runs.

## Testing

```
test/                  unit + widget tests (261 total)
integration_test/       real device/desktop tests
  playback_test.dart   real decode of the Ado and Prime Time libraries on Linux
  crossfade_test.dart  two overlapping real Ogg decoders
  online_test.dart     live LRCLIB/iTunes/MusicBrainz metadata
tool/render_app_icons.py
```

Integration tests build the real app bundle and use real files/network; they are
the proof for decoding, DSP wiring, crossfade and online clients. Device-only
surfaces are compiled but must be verified on hardware.

## Invariants

1. One `PlayerController`; all surfaces send it commands.
2. The engine owns the audio; UI never talks to libmpv directly.
3. The database path is the source of truth for the library.
4. Native code only renders surfaces and forwards commands.
5. Assets are original; presets and curves are written in-repo.
