# Sayuri implementation status

Last verified: 2026-12-30, on the owner's Linux machine
(`/home/ameya/sayuri`, Flutter from `$HOME/develop/flutter/bin`).

## Verification snapshot

| Check | Command | Result |
| --- | --- | --- |
| Static analysis | `flutter analyze` | 0 issues in `lib/` & `test/` |
| Unit/widget tests | `flutter test` | 434 / 434 pass (61.0% line coverage) |
| Release surface | `python3 tool/validate_release_surface.py` | 324 checks pass across the release workflow, nfpm, Flatpak (including the manifest↔workflow runtime pin), Inno Setup, packaging scripts, pubspec pins, the iOS appiconset, macOS, the Android manifest and monochrome icons, and the iOS/macOS/Windows now-playing surfaces (App Group store, channel agreement, widget extension point, deep-link scheme, CMake/SMTC wiring, the artwork path and thumbnail construction, CI compile steps). Database migrations are not checked here; `database_migration_test.dart` covers them under `flutter test`. |
| Workflow lint | `actionlint` 1.7.12 | clean on every workflow |
| Script lint | `shellcheck -x packaging/*/*.sh` 0.10.0 | clean |
| Package metadata | `desktop-file-validate`, `appstreamcli validate`, `flatpak-builder --show-manifest`, `xmllint` | clean |
| nfpm packaging | `nfpm package -p deb` / `-p rpm` on the staged bundle | `sayuri_1.0.0_amd64.deb` and `sayuri-1.0.0-1.x86_64.rpm` built; deps `libgtk-3-0, libmpv2 \| libmpv1` |
| Linux bundle | `flutter build linux --release` | builds `build/linux/x64/release/bundle/sayuri`, with the changelog asset bundled |
| Linux packages | `packaging/appimage`, `packaging/arch`, `nfpm` | AppImage (21 MB) built and extracted; `sayuri-1.0.0-1-x86_64.pkg.tar.zst` built; deb/rpm built, deps `libgtk-3-0, libmpv2 \| libmpv1`, icons under `/usr/share/icons/hicolor` |
| Android release signing | `flutter build apk --release --target-platform android-arm64` with a throwaway keystore | signed release APK built (50.6 MB), so the `key.properties` branch works |
| Android bundle | `flutter build apk --debug` | builds `build/app/outputs/flutter-apk/app-debug.apk` (223 MB) |
| Real decoding | `flutter test integration_test/playback_test.dart -d linux` | passes: 9/9 songs from both reference folders decode and play, position advances, no mpv errors |
| Real crossfade | `flutter test integration_test/crossfade_test.dart -d linux` | passes: two real Ogg decoders overlap, queue advances |
| Live lyrics | `flutter test integration_test/online_test.dart -d linux` | passes: LRCLIB synced lyrics and iTunes metadata return real data |
| Tag round-trip | `flutter test test/vorbis_tag_writer_test.dart` | passes: FLAC/Ogg writes verified with real ffmpeg/ffprobe |

## Implemented

| Area | State | Evidence |
| --- | --- | --- |
| Library scan (folders, excluded folders, delimiters, progress) | Implemented | unit tests, real scan of both reference folders; tag parsing and oversized-cover resizing run on background isolates and folder covers are resolved once per directory, so the scan does not block frames; every reader seeks over what it does not parse — FLAC reads only the metadata blocks, Ogg only the header packets and the last page, ID3v2 only the frames the player uses, and RIFF walks chunk headers to the `ID3 ` chunk instead of a fixed prefix; the Ogg writer streams pages out one at a time rather than buffering the file (`flac_ogg_read_test.dart` asserts a tag read of a 7 MB FLAC / 4 MB Ogg stays under 16 / 256 KiB, that an Ogg comment packet above 8 MB keeps its tags instead of truncating, and that Opus durations use the fixed 48 kHz granule clock); `scanner_artwork_test.dart` proves the scanner writes the embedded cover that `artworkPath` names (and falls back to a folder cover in place), so the flyout and the widgets always get a real file. The cache is content-keyed (one file per distinct cover, shared by every track of the album), covers longer than 640 px on a side are downscaled on a background isolate before they are written, and a rescan deletes covers no song references; before that it wrote a full copy per song at full embedded resolution, which reached hundreds of megabytes of app data on a large library |
| Automatic launch scan (empty/stale + fast 15 s delta sync on launch, preserves listening stats on unmounted roots) | Implemented (G5) | `startup_scan.dart` + `startup_scan_test.dart` (empty/stale/fresh/future clock, fast launch sync, stats & unmounted-root preservation) |
| M3U/M3U8 **and PLS** playlist import/export | Implemented (G7) | `playlist_import_export_test.dart` |
| Changelog page fed by the bundled `assets/changelog/CHANGELOG.md` | Implemented (G25) | `changelog_test.dart`, `changelog_page_test.dart` (loads the bundled asset) |
| Local artwork picking in the tag editor | Implemented (G17 partial) | `tag_editor_artwork_test.dart`: injected picker → cover field → save → `TagIO.read` returns the bytes |
| Custom Material You palettes (hue / variant / contrast) | Implemented (G11) | `theme_editor_test.dart` (hue changes scheme, contrast ratio, monochrome, AMOLED) |
| Theme editor screen at `/theme-editor` | Implemented (G12) | `theme_editor_test.dart`, `settings_search_test.dart` |
| Settings search | Implemented (G13) | `settings_search_test.dart` |
| Artist portrait + biography on the artist screen | Implemented (G10) | `artistInfoProvider` merges Last.fm, keyless iTunes and keyless Wikipedia; `artist_info_test.dart`, `artist_detail_test.dart` |
| Sharing (song file, playlist M3U, text) | Implemented (G15) | `share_service_test.dart` |
| Seven widget styles | Implemented (G6) | six extra layouts + providers, each with its own picker label, description and preview layout; widgets draw the track cover and cold-start taps open the app |
| iOS/macOS WidgetKit widgets and Windows transport controls | Implemented, unverified (compiled in CI); the iOS embed phase is forced ahead of Flutter's "Thin Binary" by the single shared guard `tool/check_ios_widget_phases.py` (which `tool/configure_widget_targets.rb` now delegates to instead of carrying its own xcodeproj phase logic), which also drops Thin Binary's Info.plist input — the two changes that stopped Xcode's "Cycle inside Runner" failure, and the iOS IPA job has since built and uploaded the IPA on CI (careful: Flutter's own thin-binary migration re-adds that input during each `flutter build ios`, so the phase order is what must hold) | shared App Group snapshot store, `com.sayuri/now-playing` channel, all seven SwiftUI widget styles (`SayuriWidgetBundle` matching Android's seven styles: artwork, title/artist, transport Links), MPNowPlayingInfoCenter + remote commands on macOS, Windows System Media Transport Controls with the cover opened and decoded on a thread-pool thread (the class is agile/MTA), never on the Flutter platform thread, and with the flyout cleared rather than showing the previous track's art when that cover file cannot be read; WidgetKit extension targets injected by `tool/configure_widget_targets.rb` in CI; not built on this host. **Widget parity gap:** Windows exposes SMTC only and Linux has no home-screen widget; Android, iOS, and macOS ship all seven styles. |
| iOS target (audio session, Now Playing + remote commands, Documents library, Cast entitlements) | Generated and wired | not built (no Xcode on this host) |
| Release workflow for Android/iOS/Linux/Windows/macOS with in-place upgrades | Implemented; iOS IPA proven on CI | run [47930906036](https://github.com/ameya-deshpande-5056/sayuri/actions/runs/47930906036) at `3a8dc77`: "iOS IPA (unsigned)" green, `Sayuri-0.0.4-ios-unsigned.ipa` (18.5 MB, sha256 `859ec659…`) attached to the v0.0.4 release, and publish green. The first attempt left "macOS arm64" cancelled after 15 min with zero steps (no runner was ever assigned); `gh run rerun --failed` gave it a runner, it built, and the whole run is now green with every release asset rebuilt |
| Database (songs, playlists, play events, pinned items, impressions, folder rules; schema v4 with versioned migrations, raw SQL) | Implemented (G23, Sec 21.2) | database tests; `database_migration_test.dart` upgrades a real v1 file through v2, v3, and v4 in place; `audio_only_indexing_test.dart` verifies `purgeNonAudioSongs()` and audio-only scanning |
| Localisation (English, Hindi, Spanish; per-app language) | Implemented (G16) | `flutter_localizations` + `l10n.yaml` + `lib/l10n/*.arb`; `localization_test.dart` (locales, translations, plural, delegate support) |
| TTML timed lyrics with background vocals (G32) | Implemented | `ttml.dart`, `LyricsFileStore` `.ttml` sidecars, `KaraokeLine` background line; `ttml_lyrics_test.dart` |
| Playlist duplicate removal + save queue as playlist (G33) | Implemented | `removeDuplicatePlaylistSongs`, `PlaylistMenu`, `QueueSheet`; `library_data_test.dart` |
| Delete from device (G34) | Implemented | `song_deletion.dart` + `SongMenuSheet` confirmation + `MainActivity.deleteMediaFile`; `song_deletion_test.dart` |
| Duration range filter + include singles + album artists (G35/G36) | Implemented | `library_filters.dart`, `albumArtists()`, `/album-artists`, Settings → Library; `library_filters_test.dart`, `library_data_test.dart` |
| Artwork overrides for album/artist/playlist (G37) | Implemented | `artwork_override_store.dart`, `artwork_overrides` table, three menu actions; `library_filters_test.dart` |
| Six daily mixes + time-of-day mix (G45) | Implemented | `recommendations.dart` (`dailyMixes`, `timeOfDayMix`, `allMixes`); `daily_mixes_test.dart` |
| MediaStore playlist import + smart-playlist intervals (G46) | Implemented | `mediastore_playlist_import.dart`, Android import action, `recentlyAddedDays`/`recentlyPlayedDays`; `metadata_jobs_test.dart` |
| Wikidata artist provider + automatic artwork backfill (G44) | Implemented | `WikidataArtistProvider`, `metadata_backfill.dart`, `artwork_backfill_job.dart`, Settings → Tags; `metadata_jobs_test.dart` |
| Volume boost + limiter + reverb, pitch lock, non-RG preamp (G47/G41) | Implemented | `EqualizerConfig.volumeBoostDb`/`reverb` with `alimiter`, `_effectivePitch`, `replayGainPreampMissingDb`; `library_filters_test.dart` |
| Headset auto-play, keep shuffle, mini-player extra controls, lock-screen artwork/blur (G40/G39) | Implemented (compiled into APK) | `AudioDeviceCallback`/`ACTION_HEADSET_PLUG` → `headsetConnected`, `keepShuffle`, `miniPlayerExtraControls`, `displayOptions`; device check outstanding |
| Post-crash diagnostic prompt (G48) | Implemented | `crash_reporter.dart`, `FlutterError.onError`/`PlatformDispatcher.onError` in `main.dart`, dialog in `app.dart`; `crash_reporter_test.dart` |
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
| Word-level (karaoke) lyrics from enhanced LRC, with word timings kept by the editor (G26) | Implemented | `karaoke_lyrics_test.dart` (word parsing, offset, `toLrc` round-trip, progress maths, widget highlight and fallback) |
| Online lyrics: LRCLIB, NetEase, Kugou clients | Implemented; LRCLIB live-verified | `online_test.dart` |
| Metadata/artwork: iTunes, Deezer, MusicBrainz, Cover Art, optional Last.fm | Implemented; iTunes and MusicBrainz live paths verified (Deezer region-closed, MusicBrainz throttled) | `online_test.dart` |
| Artist metadata: portrait + biography with Last.fm → iTunes → Wikipedia fallback | Implemented (G10) | `artist_info_test.dart` (merge, parse, keyless providers), `artist_detail_test.dart` (screen) |
| Tag reading: ID3v1/v2.3/2.4, FLAC, Ogg/Opus, M4A/MP4 (`ilst`), RIFF/INFO, APIC/`covr` artwork | Implemented | `tag_io_test.dart`, `mp4_and_lyrics_test.dart` |
| Tag writing: ID3v2.4 (MP3), FLAC, Ogg/Opus, M4A/MP4 (`ilst` + `stco`/`co64`), artwork, embedded lyrics | Implemented | `vorbis_tag_writer_test.dart`, `mp4_and_lyrics_test.dart` with real ffmpeg/ffprobe |
| Tag editor UI (single & batch multi-select) | Implemented | smoke test |
| Listening statistics (totals, top lists, heatmap, streaks) | Implemented | stats unit tests + UI |
| Theming (light/dark/system, dynamic colour, custom palettes, AMOLED, accents, 14 now-playing themes, grid, nav items, home rows, theme editor) | Implemented | `theme_editor_test.dart`, `settings_search_test.dart` |
| Backup/restore (versioned JSON: settings, playlists, pins, play events, favourites) | Implemented | `database_backup_test.dart` |
| M3U/M3U8 playlist import/export | Implemented | `playlist_import_export_test.dart`; native file/save pickers wired into the playlists UI |
| List sorting for songs, albums, artists, genres, folders and playlists | Implemented (G8) | Sort menus write through `SortActions` into persisted `AppSettings`; `sort_persistence_test.dart` (JSON round-trip, restart, folder/playlist ordering, unknown-value fallback) |
| Home artist rows (Artists, Top, On repeat, Trending, Forgotten) | Implemented (G21) | Artist cards come from `RecommendationEngine.artistCatalog` through `HomeArtistSection`; `home_artists_test.dart` (aggregation, row generation, render/tap) |
| Home shortcut categories (create, rename, reorder, pick shortcuts) | Implemented (G14) | persisted in `AppSettings.shortcutCategories`; editor at `/shortcut-categories`; `shortcut_categories_test.dart` (model, old flat list upgrade, editor, persistence) and `home_shortcuts_test.dart` (`HomeShortcutSection` renders two categories, routes a tapped shortcut and hides an empty category) |
| Scheduled backup (Android WorkManager 6 h, desktop 30 min timer, every interval/off) | Implemented and wired; schedule logic unit-tested | `backup_schedule_test.dart` |
| Android MediaSession + media notification + media buttons | Implemented (compiled into APK) | not device-verified |
| Android Auto / Wear OS `MediaBrowserService` | Implemented (compiled into APK) | not device-verified |
| Home-screen now-playing widget + controls (cover art, per-style picker entries, transport buttons) | Implemented (compiled into APK) | not device-verified |
| Chromecast discovery/connect/local-file streaming/controls | Implemented (compiled into APK) | not device-verified |
| Linux MPRIS2 D-Bus controls & Flatpak packaging | Implemented; Linux debug build passed (`mpris_bridge.cc`) | `org.mpris.MediaPlayer2.sayuri` compiled & linked; Flatpak manifest updated (`:rw`, `--own-name`, `libmpv.so.2` staged in CI); needs `playerctl` & clean `25.08` sandbox check |
| App icons (Android legacy + adaptive + monochrome, Linux hicolor, iOS and macOS appiconsets, Windows `.ico`, store PNGs) | Regenerated via `tool/render_app_icons.py`: the colour master for everything else, and the flower glyph vector for the Android 13 monochrome layer (`drawable-*/ic_launcher_monochrome.png`, referenced by `mipmap-anydpi-v26/ic_launcher.xml`) | sizes verified, monochrome drawable packaged in the APK, no alpha channel in the iOS/macOS sets, APK built |
| Automatic app icons source workflow | `store/icon/`, `tool/render_app_icons.py`, pubspec `flutter_launcher_icons` pointed at the new master | — |

## Remaining work and gaps

A complete, evidence-based comparison against the decompiled Oto Music 5.1.8 is
in [OTO_GAP_LIST.md](OTO_GAP_LIST.md): 49 concrete gaps (G1–G49), now **49
closed, 0 partial, 0 open**, each row citing both the Oto 5.1.8 class/string it
matches and the Sayuri file/test that implements it (see the
"APK-referenced audit" section at the end of that document). The Oto-parity batch closed G16
(English/Hindi/Spanish ARB localisation) and G32–G48 (TTML lyrics, playlist
dedupe, delete from device, duration filter/singles/album artists, artwork
overrides, three more Now Playing themes, mini-player/lock-screen controls,
headset auto-play and keep-shuffle, pitch lock and non-RG preamp, tag
merge/composer/release type, Wikidata + artwork backfill, daily/time-of-day
mixes, MediaStore playlist import and smart-playlist intervals, reverb/limiter,
and the crash reporter). The previously partial rows G18, G28 and G30 are now
closed at the software level: the scoped-storage tag fallback and its
`writeMediaStoreFile` payload, the Cast retry/teardown policy and the
media-button action routing (`canonicalTransportAction`) are all asserted by
tests. What remains is only the OS boundary — the MediaStore consent dialog, a
real Cast receiver/head unit and a Bluetooth headset — documented with manual
device steps in the audit section; no test is skipped.

The 2026-12-07 re-audit opened every citation in the APK. It corrected several
imprecise references (G2, G8, G9, G13, G15, G22, G23, G26, G27, G45–G49 — listed
at the end of the gap register) and two real behaviour differences: Oto's crash
reporting is gated by `acra.enable`, which defaults to **false**, so Sayuri's
`crashReporting` is now off by default and opt-in from Settings → About; and
the tablet grid breakpoint, Cast reconnection policy and lock-pitch rule are now
pure, tested helpers (`layout_breakpoints_test.dart`, `cast_reconnect_test.dart`,
`playback_pitch_test.dart`) instead of untested widget code.

### Blocking gaps found by the Oto comparison

All three original blockers are closed: `INTERNET`/`ACCESS_NETWORK_STATE` are in
the main manifest (G1), the first-run runtime permission request runs from `main.dart` (G2,
G4), and the Cast/Wi-Fi permissions are declared with `neverForLocation` (G3).
The open gap list is now documentation and polish; see
[OTO_GAP_LIST.md](OTO_GAP_LIST.md).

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
4. **Windows media flyout.** Build and run on Windows and play a track with an
   embedded cover and one with only a folder cover: the flyout and the volume
   overlay should show the art, switching tracks should replace it, and a track
   whose cover file is deleted between pushes should clear the flyout while
   playback keeps going. The scanner's cover write is tested on its
   platform-agnostic path (`scanner_artwork_test.dart` with an injected cache
   directory); the default directory comes from `path_provider_windows` and the
   C++ is compiled only by the Windows CI job, so neither has run here.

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
6. **Distribution packaging.** `.github/workflows/release.yml` and
   `packaging/` build APKs, an unsigned IPA, deb/rpm/pkg.tar.zst/AppImage/
   Flatpak/tarball, Windows installer + zip and macOS dmg + zip. Release APKs
   need the four `ANDROID_KEYSTORE_*` secrets to keep one signing key across
   versions; without them Gradle falls back to the debug key, which cannot
   upgrade a released install. The IPA is unsigned (no Apple certificate here).
   The workflow has a `validate` job (validator + actionlint + shellcheck +
   analyze + tests) that every build job depends on, but the workflow itself has
   not run on GitHub from this host. Store listing copy and a project licence
   are still open.
7. **Android exit crash in libmpv.** Finishing the activity while a decoder
   is alive destroys the Flutter engine, which shuts the Dart isolate down; a
   media_kit player still alive then calls a deleted FFI callback from its mpv
   thread and the process aborts (`Callback invoked after it has been deleted`,
   media-kit#1477). Every engine registers in `EngineRegistry` and is disposed
   before the app leaves: `LibraryShell` intercepts back while a track is loaded
   or a scan is probing, and `AppLifecycleListener.onDetach` covers other
   teardown paths. Covered by `engine_registry_test.dart` and compiled; not
   checked on a phone. An activity the OS destroys while a decoder lives (task
   swipe, "Don't keep activities") can still race the isolate shutdown; the
   native fix is media-kit#1490.
8. **iOS.** Target generated (`ios/`, `media_kit_libs_ios_audio`, background
   audio, Now Playing/remote commands, Chromecast Bonjour keys, Documents as the
   library). It has not been built or run — this host has no Xcode — so the iOS
   audio session and lock-screen controls are unverified.

### Documentation and housekeeping

- [x] `docs/OTO_GAP_LIST.md`: complete Sayuri vs Oto Music 5.1.8 gap register.
- [x] Reconcile every G1–G49 row with the code: closed rows name their file,
  partial rows name the hardware check that is still outstanding, and no row is
  left open.


- [x] `README.md`, `AGENTS.md`, `docs/GOALS.md`, `docs/ARCHITECTURE.md` and this
  status file.
- [x] `LICENSE` (MIT) and `THIRD_PARTY_NOTICES.md` (committed `c09d242`).
- [x] `docs/DEPENDENCY_MIGRATION.md` (tracks `sqlite3_flutter_libs` EOL and pinned overrides).
- [x] Release notes / changelog (`assets/changelog/CHANGELOG.md`).
