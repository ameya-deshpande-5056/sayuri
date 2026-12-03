# Sayuri implementation status

Last verified: 2026-12-03, on the owner's Linux machine
(`/home/ameya/sayuri`, Flutter from `$HOME/develop/flutter/bin`).

## Verification snapshot

| Check | Command | Result |
| --- | --- | --- |
| Static analysis | `flutter analyze` | 0 errors, 0 warnings; 14 pre-existing `RadioListTile`/`onChanged` deprecation infos |
| Unit/widget tests | `flutter test` | 116 / 116 pass |
| Linux bundle | `flutter build linux --debug` | builds `build/linux/x64/debug/bundle/sayuri` |
| Android bundle | `flutter build apk --debug` | builds `build/app/outputs/flutter-apk/app-debug.apk` (223 MB) |
| Real decoding | `flutter test integration_test/playback_test.dart -d linux` | passes: 9/9 songs from both reference folders decode and play, position advances, no mpv errors |
| Real crossfade | `flutter test integration_test/crossfade_test.dart -d linux` | passes: two real Ogg decoders overlap, queue advances |
| Live lyrics | `flutter test integration_test/online_test.dart -d linux` | passes: LRCLIB synced lyrics and iTunes metadata return real data |
| Tag round-trip | `flutter test test/vorbis_tag_writer_test.dart` | passes: FLAC/Ogg writes verified with real ffmpeg/ffprobe |

## Implemented

| Area | State | Evidence |
| --- | --- | --- |
| Library scan (folders, excluded folders, delimiters, progress) | Implemented | unit tests, real scan of both reference folders |
| Database (songs, playlists, play events, pinned items, impressions, folder rules; schema v1, raw SQL) | Implemented | database tests |
| Browsing (songs, albums, artists, genres, folders, playlists, smart playlists), search, pinned items | Implemented | widget/unit tests, smoke test |
| Queue, repeat, shuffle, history | Implemented | `queue_test.dart` |
| Universal decoding (media_kit/libmpv + FFmpeg, APE/WavPack/DSD/TTA/MPC/ALAC/E-AC-3/TrueHD…) with system-engine fallback | Implemented | real playback integration test; bundled Android `libmpv.so` decoder flags inspected |
| Gapless preparation | Implemented | controller unit tests, crossfade test |
| True dual-deck crossfade with equal-power curves | Implemented | `crossfade_test.dart` (unit) + integration test |
| Equalizer (10/16/32 bands, presets, bass boost, virtualizer) applied as mpv `af` chain | Implemented | filter-chain unit tests; wired in `MediaKitEngine` |
| AutoEq profile import + built-in neutral catalogue | Implemented | AutoEq parser tests |
| ReplayGain (track/album + preamp), pause on duck, speed/pitch | Implemented | unit tests |
| Sleep timer (fade-out, finish track) | Implemented | unit tests |
| Lyrics: synced `.lrc` parser, sidecar store, embedded (`USLT`/`SYLT`, Vorbis `LYRICS`, MP4 `©lyr`), editor | Implemented | `lrc_test.dart`, `mp4_and_lyrics_test.dart` |
| Online lyrics: LRCLIB, NetEase, Kugou clients | Implemented; LRCLIB live-verified | `online_test.dart` |
| Metadata/artwork: iTunes, Deezer, MusicBrainz, Cover Art, optional Last.fm | Implemented; iTunes and MusicBrainz live paths verified (Deezer region-closed, MusicBrainz throttled) | `online_test.dart` |
| Tag reading: ID3v1/v2.3/2.4, FLAC, Ogg/Opus, M4A/MP4 (`ilst`), RIFF/INFO, APIC/`covr` artwork | Implemented | `tag_io_test.dart`, `mp4_and_lyrics_test.dart` |
| Tag writing: ID3v2.4 (MP3), FLAC, Ogg/Opus, M4A/MP4 (`ilst` + `stco`/`co64`), artwork, embedded lyrics | Implemented | `vorbis_tag_writer_test.dart`, `mp4_and_lyrics_test.dart` with real ffmpeg/ffprobe |
| Tag editor UI (single & batch multi-select) | Implemented | smoke test |
| Listening statistics (totals, top lists, heatmap, streaks) | Implemented | stats unit tests + UI |
| Theming (light/dark/system, dynamic colour, AMOLED, accents, 10 now-playing themes, grid, nav items, home rows) | Implemented | widget tests |
| Backup/restore (versioned JSON: settings, playlists, pins, play events, favourites) | Implemented | `database_backup_test.dart` |
| M3U/M3U8 playlist import/export | Implemented | `playlist_import_export_test.dart`; native file/save pickers wired into the playlists UI |
| Album, artist and genre collection sorting | Implemented | Name and song-count controls in each grid/list |
| Scheduled backup (Android WorkManager 6 h, desktop 30 min timer, every interval/off) | Implemented and wired; schedule logic unit-tested | `backup_schedule_test.dart` |
| Android MediaSession + media notification + media buttons | Implemented (compiled into APK) | not device-verified |
| Android Auto / Wear OS `MediaBrowserService` | Implemented (compiled into APK) | not device-verified |
| Home-screen now-playing widget + controls | Implemented (compiled into APK) | not device-verified |
| Chromecast discovery/connect/local-file streaming/controls | Implemented (compiled into APK) | not device-verified |
| Desktop targets (Linux, Windows, macOS) with titles, sizes, icons, install rules | Generated; Linux built | Windows/macOS builds require their host OS |
| App icons (Android legacy + adaptive + monochrome, Linux hicolor, macOS appiconset, Windows `.ico`, store PNGs) | Regenerated from `store/icon/sayuri-icon-v9.svg` via `tool/render_app_icons.py` | sizes verified, APK built |
| Automatic app icons source workflow | `store/icon/`, `tool/render_app_icons.py`, pubspec `flutter_launcher_icons` pointed at the new master | — |

## Remaining work and gaps

A complete, evidence-based comparison against the decompiled Oto Music 5.1.8 is
in [OTO_GAP_LIST.md](OTO_GAP_LIST.md): 31 concrete gaps (G1–G31), including
the release `INTERNET` permission, runtime permission onboarding, Cast
discovery permissions, the missing six widget styles (G6 - 7 styles now implemented),
playlist import/export, sorting beyond songs, automatic library scans and
artist images/info (G10 - Last.fm metadata added).

### Blocking gaps found by the Oto comparison

1. **`INTERNET` is only in the debug/profile manifests.** Release builds cannot
   reach LRCLIB, iTunes, MusicBrainz, cover art or Cast artwork. (G1)
2. **No runtime permission onboarding.** `permission_handler` is never used in
   `lib/`; `READ_MEDIA_AUDIO` and `POST_NOTIFICATIONS` may never be granted on
   Android 13+. (G2, G4)
3. **Cast discovery permissions are missing** (`NEARBY_WIFI_DEVICES`,
   `ACCESS_LOCAL_NETWORK`, `ACCESS_WIFI_STATE`,
   `CHANGE_WIFI_MULTICAST_STATE`). (G3)

### Must be verified on hardware (no device/receiver on this host)

1. **Android playback + OS surfaces.** Install the debug APK on a phone and check
   notification/lock-screen controls, Bluetooth and headset buttons, Android
   Auto, Wear OS browsing, the widget, and `libmpv` playback of
   APE/WavPack/DSD/TTA/E-AC-3 files.
2. **Chromecast end to end.** Cast the reference FLAC/E-AC-3 files to a real
   Cast receiver on the same Wi-Fi, check seeking, pause/resume, disconnect and
   resuming on the phone, and codec coverage of the receiver.
3. **Scheduled backup on a device.** Change the interval, wait for a real
   WorkManager run, confirm the JSON file appears and restoration succeeds.

### Known implementation gaps

1. **EQ on the system engine.** `SystemAudioEngine.setEqualizer` is a no-op;
   EQ/AutoEq reaches the audio only on the universal engine (the default). The
   Settings UI documents that the system engine exists for compatibility.
   Next step (optional): an Android `Equalizer`/`DynamicsProcessing` effect
   bridge, which would be a second DSP path.
2. **Windows and macOS builds.** The projects are generated and configured, but
   they need MSVC/Xcode; Linux builds are the verified desktop path. Next step:
   build on Windows and macOS and fix platform-specific issues.
3. **Linux release bundle.** The current debug bundle is verified; the release
   packaging should be rebuilt after the latest changes before distribution.
4. **Deezer from this region.** The client is implemented, but Deezer reports
   `open: false` for India, so track lookups return nothing here; the live test
   skips it with that evidence.
5. **MusicBrainz throttling.** The client sends a descriptive User-Agent and
   retries 503/429, but this IP is rate-limited right now; the live test skips
   after retries and still passes through the combined service (iTunes).
6. **Distribution packaging.** The APK is signed with debug keys; a release
   keystore, store listing copy and a project licence are not in the repository
   yet. Store PNGs exist (`store/playstore.png`, `store/appstore.png`).
7. **iOS.** Not a target (see GOALS.md: Android, Linux, Windows, macOS). The
   Cast/Car plist keys for iOS are therefore not present.

### Documentation and housekeeping

- [x] `docs/OTO_GAP_LIST.md`: complete Sayuri vs Oto Music 5.1.8 gap register.
- [ ] Close or revise each G1–G31 item there as work lands, with evidence.


- [x] `README.md`, `AGENTS.md`, `docs/GOALS.md`, `docs/ARCHITECTURE.md` and this
  status file.
- [ ] `LICENSE` (owner decision).
- [ ] Release notes / changelog for the first public build.
