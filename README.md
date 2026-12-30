<div align="center">

# Sayuri

<img src="assets/icons/sayuri.png" alt="Sayuri app icon" width="128" height="128" />

**A clean-room, open-source local music player for Android, iOS, Linux, Windows and macOS.**

Built to match Oto Music feature-for-feature — including the features Oto sells as premium — while keeping every asset, preset and filter written from scratch.

[![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter&logoColor=white)](https://flutter.dev)
[![Dart](https://img.shields.io/badge/Dart-3.5%2B-0175C2?logo=dart&logoColor=white)](https://dart.dev)
[![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20iOS%20%7C%20Linux%20%7C%20Windows%20%7C%20macOS-lightgrey)](#)
[![License](https://img.shields.io/badge/license-MIT-green)](#)

</div>

- **Your files, your player.** Point Sayuri at one or more folders; it reads the
  tags and artwork already in your library and never phones home to play a song.
- **Every format the decoder can open.** Playback goes through
  [libmpv](https://github.com/mpv-player/mpv)/FFmpeg, so APE, WavPack, DSD,
  TTA, Musepack, ALAC, FLAC, E-AC-3 (Dolby Digital Plus) and TrueHD decode in
  the same player as MP3, AAC, Ogg/Opus and WAV.
- **One player, every surface.** The phone speaker, headphones, Bluetooth,
  the Android notification and lock screen, Android Auto, Wear OS, the
  home-screen widget and Chromecast all drive the same Flutter player.

## Features

| Area | What works today |
| --- | --- |
| Library | Folder scan, incremental rescan, tags and embedded artwork, album/artist/genre/folder/playlist browsing with a persisted sort choice per list, smart playlists (favourites, most played, recently added…), search, multi-folder and excluded-folder settings, artist/genre delimiters |
| Playback | Queue with repeat and shuffle, lazy queue/position persistence across restarts, pre-warmed gapless playback, true dual-deck crossfade, sleep timer with fade-out and finish-track, speed and pitch, ReplayGain (track/album, preamp), pause/duck on audio focus & headphone disconnect |
| Decoding | Universal libmpv engine (bundled on Android and desktop) with automatic fallback to the platform decoder for native-looking files; the engine is selectable in Settings |
| Equalizer | 10/16/32-band graphic EQ with presets, bass boost, virtualizer, and an AutoEq parametric-profile importer + built-in catalogue |
| Lyrics | Sidecar `.lrc` files, synced lyric view with word-by-word karaoke highlighting from enhanced LRC, alignment and font scaling, live LRCLIB/NetEase/Kugou lookup with reorderable provider picker & fallback diagnostics, in-app lyrics editor that keeps word timings |
| Tags | Read and write ID3v2 (MP3), FLAC and Ogg/Opus tags, including artwork; read ID3v1, FLAC, Ogg/Opus and RIFF tags; batch tag editor |
| Metadata | Artwork/metadata lookup through iTunes, Deezer, MusicBrainz, Cover Art Archive and optional Last.fm; artist pages show a portrait and biography from Last.fm, with keyless iTunes and Wikipedia fallbacks |
| Statistics | Listening time, plays, top songs/albums/artists, heatmap, busiest day, streaks and averages |
| Customisation | Light/dark/system, Material You dynamic colour, custom palettes (hue, scheme variant, contrast) with a live theme editor at Settings → Appearance → **Theme editor**, AMOLED black, accent presets, eleven pixel-accurate now-playing themes (including Editorial/Editorial Blur with falling-letter titles & animated mist lyrics backdrop, Material You, Glow, Shimmer), configurable grid and bottom navigation, reorderable home rows, pinned circular shortcuts and settings search |
| Sharing | Share a song's audio file, a playlist as an M3U file, or plain text (lyrics) from the song and playlist menus |
| Backup | Versioned JSON backup/restore of settings, playlists, favourites, pins and play history; scheduled backups through Android WorkManager or a desktop timer; manual export/import |
| Android surfaces | MediaSession + media notification, Bluetooth/media buttons, Android Auto and Wear OS `MediaBrowserService` library, seven home-screen now-playing widget styles (each with its own picker entry, preview and cover art), Chromecast discovery/connect/streaming |
| iOS surfaces | `AVAudioSession` playback category for background audio, Now Playing info and lock-screen/remote commands through `com.sayuri/ios-playback`, all seven WidgetKit now-playing widget styles, Chromecast local-network discovery, Documents folder as the library |
| Platforms | Android (universal, armv7, arm64, x86_64 APKs), iOS (IPA), Linux x64/aarch64 (deb, rpm, pkg.tar.zst, AppImage, Flatpak, tarball), Windows x64/arm64 (installer + zip), macOS x64/arm64 (dmg + zip) |

## Supported formats

Decoding is delegated to FFmpeg inside libmpv; the bundled Android `libmpv.so`
and the system libmpv on Linux/macOS decode (among others):

MP3, AAC/M4A, FLAC, ALAC, WAV, AIFF, Ogg Vorbis, Opus, APE (Monkey's Audio),
WavPack, DSD (DSF/DFF), TTA, Musepack, E-AC-3 5.1, TrueHD, DTS.

Tag support:

- **Write:** ID3v2.4 (MP3), FLAC Vorbis comments + picture, Ogg/Opus
  Vorbis comments + picture.
- **Read:** ID3v2.3/2.4, ID3v1, FLAC, Ogg/Opus, RIFF/INFO, embedded artwork
  and stream-level tags.

M4A/MP4 `ilst` atoms and embedded `USLT`/`SYLT` lyric frames are read and
written. Not yet covered: dedicated tag paths for AIFF, APE, WavPack, DSF and
TTA (playback works; those tags fall back to path-derived values). See
[docs/STATUS.md](docs/STATUS.md).

## Build and run

```bash
export PATH="$HOME/develop/flutter/bin:$PATH"

flutter pub get
flutter run -d linux        # or windows, macos
flutter run -d <android-id> # or an iOS simulator/device on macOS
```

Requirements: Flutter (Dart 3), Linux needs `sqlite3` and the `libmpv.so.2`
system library; Android builds are self-contained (media_kit bundles `libmpv`).
Android requires `minSdk 28`.

```bash
# Checks
flutter analyze
flutter test

# Bundles
flutter build linux --debug
flutter build apk --debug            # ~223 MB debug APK
flutter build apk --release --target-platform android-arm64

# Real decode / real network integration tests (Linux, opens a window on :0)
timeout 500 flutter test integration_test/playback_test.dart -d linux
timeout 500 flutter test integration_test/crossfade_test.dart -d linux
timeout 500 flutter test integration_test/online_test.dart -d linux
```

## Releases

Pushing a `v*` tag (or running the **Release** workflow manually) builds every
platform and attaches it to the GitHub release:

| Target | Artefacts |
| --- | --- |
| Android | universal APK, `arm64-v8a`, `armeabi-v7a`, `x86_64` APKs |
| iOS | unsigned `.ipa` (signing needs your Apple certificate) |
| Linux x86_64 / aarch64 | `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`, `.flatpak`, `.tar.gz` |
| Windows x64 / arm64 | Inno Setup installer and portable `.zip` |
| macOS x64 / arm64 | `.dmg` and `.zip` |

Every build keeps the same application id, package name and signing identity and
carries an increasing build number, so a new release installs **over** the
existing app without uninstalling it. Who signs what, and the four
`ANDROID_KEYSTORE_*` secrets, are described in
[packaging/README.md](packaging/README.md).

Every build job depends on a `validate` job that runs
`tool/validate_release_surface.py`, actionlint over all workflows, shellcheck
over the packaging scripts, `flutter analyze` and `flutter test`. The validator
checks the workflow's upload paths against the steps that produce them, the
nfpm/Flatpak/desktop/AppStream/Inno recipes, and the iOS/macOS bundle ids,
version keys, deployment targets and native channel names.

## Architecture at a glance

```
lib/
  core/            models, Drift database, router, settings, theme, shared widgets
  features/
    library/       scanner, providers, library UI
    player/        queue, controller, engines (libmpv + system), DSP, Android bridge
    equalizer/     EQ math, presets, AutoEq parser/catalogue, UI
    tags/          tag IO (ID3v2/FLAC/Ogg), Vorbis writer, metadata providers
    lyrics/        LRC parser, sidecar store, online providers, lyrics UI
    backup/        versioned JSON backup, scheduling, UI
    cast/          Chromecast controller, range-capable local media server, UI
    stats/         listening aggregation, UI
    home/ albums/ artists/ genres/ folders/ playlists/ songs/ settings/ about/
android/           MediaBrowserService, widget provider, Flutter↔native bridge
ios/               Runner project, Now Playing bridge, iOS surface keys
.github/workflows/release.yml   tagged releases for every platform
packaging/         deb/rpm, Arch, AppImage, Flatpak, Inno Setup recipes
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the data flow,
[docs/STATUS.md](docs/STATUS.md) for the implementation matrix,
[docs/OTO_GAP_LIST.md](docs/OTO_GAP_LIST.md) for the gap register and its
APK-referenced audit against the decompiled Oto Music 5.1.8 (49/49 closed; the
remaining device-only steps are listed there), and [docs/GOALS.md](docs/GOALS.md) for the
product goals and acceptance criteria.

## Verification status

Proven on this host:

- `flutter analyze`: no issues.
- `flutter test`: the full suite passes (434 tests), including the palette
  generator and theme editor, PLS import/export with sparse indices, the
  startup-scan decision, fast launch delta sync & unmounted-root listening-stats
  preservation, artist & genre delimiter splitting, the exit engine registry,
  the scanner's cover extraction, changelog asset
  loading, local artwork persistence,
  settings search, the home shortcut categories editor and feed row, the
  v1 → v2 → v3 database upgrade (composer/release type, artwork overrides),
  sharing, and the artist portrait/biography lookup with its keyless iTunes and
  Wikipedia fallbacks. The Oto-parity batch adds duration filters, singles,
  artwork overrides, TTML lyrics (word spans, background vocals), the six daily
  mixes and time-of-day mix, delete-from-device, MediaStore playlist import,
  missing-artwork backfill, the crash reporter and the English/Hindi/Spanish
  ARB catalogue.
- `tool/validate_release_surface.py`: 324 checks pass (the release workflow,
  nfpm, Flatpak — including the manifest↔workflow runtime pin — Inno Setup,
  packaging scripts, pubspec pins; the iOS appiconset against `Contents.json`
  — every size, no alpha, no stale files — the five Android monochrome layers
  plus their adaptive-icon reference, and the Windows SMTC artwork path and
  thumbnail construction). Database migrations are not checked by this script
  — `database_migration_test.dart` covers them under `flutter test`;
  actionlint 1.7.12,
  shellcheck 0.10.0, `desktop-file-validate`, `appstreamcli validate`,
  `flatpak-builder --show-manifest` and `xmllint` are clean, and nfpm packages
  deb + rpm from the staged tree.
- `flutter build linux --debug` and `flutter build apk --debug` succeed.
- Real decode/playback integration tests pass against
  `/home/ameya/Music/Ado - UTAS SONGS ONE PIECE FILM RED` and
  `Prime Time Golden Hour Show (Soundtrack) - Single` (9 songs, E-AC-3 5.1 and
  ALAC, EQ applied, position advances, no mpv errors).
- True dual-deck crossfade integration test passes with two overlapping real
  Ogg decoders.
- FLAC/Ogg tag writing round-trips through real ffmpeg/ffprobe.
- Live online test: LRCLIB synced lyrics and iTunes metadata return real data.

Not yet proven (needs hardware):

- Android device playback, media notification, lock screen, Bluetooth buttons,
  Android Auto/Wear OS and the home-screen widget.
- Chromecast end-to-end streaming to a real receiver.
- Windows and macOS builds (no MSVC/Xcode on this Linux host).
- iOS build, background audio and lock-screen controls (no Xcode on this host).
- The release workflow end to end (it needs a `v*` tag and the Android
  keystore secrets; see [packaging/README.md](packaging/README.md)).
- Audible EQ result (filter chain is applied and unit-tested, but not heard).
- A scheduled background backup firing on a real device.

## App icon

One design ships on every platform. `store/icon/sayuri-icon-v9.svg` is the
source; `tool/render_app_icons.py` (Pillow) renders
`store/icon/sayuri-icon-2048.png` into the Android launcher/adaptive icons,
Linux hicolor sizes, the iOS and macOS appiconsets, Windows `.ico` and the
store listings. The Android 13 monochrome layer is rasterised from the flower
glyph vector (`res/drawable/ic_stat_sayuri.xml`), since the system only uses
that layer's alpha for themed icons.

## Credits

Sayuri is original work. It uses Flutter, media_kit/libmpv/FFmpeg, Drift,
Riverpod, go_router, flutter_chrome_cast and workmanager under their own
licences. AutoEq-style profile parsing reads user-supplied parametric filters;
the built-in correction curves are written for Sayuri, not copied from a
third-party measurement database.
