# Sayuri

Sayuri is a clean-room, open-source local music player for Android, Linux,
Windows and macOS. It is built to match Oto Music feature-for-feature —
including the features Oto sells as premium — while keeping every asset, preset
and filter written from scratch.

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
| Library | Folder scan, incremental rescan, tags and embedded artwork, album/artist/genre/folder/playlist browsing, smart playlists (favourites, most played, recently added…), search, multi-folder and excluded-folder settings, artist/genre delimiters |
| Playback | Queue with repeat and shuffle, gapless preparation, true dual-deck crossfade, sleep timer with fade-out and finish-track, speed and pitch, ReplayGain (track/album, preamp), pause on audio duck |
| Decoding | Universal libmpv engine (bundled on Android and desktop) with automatic fallback to the platform decoder for native-looking files; the engine is selectable in Settings |
| Equalizer | 10/16/32-band graphic EQ with presets, bass boost, virtualizer, and an AutoEq parametric-profile importer + built-in catalogue |
| Lyrics | Sidecar `.lrc` files, synced lyric view, alignment and font scaling, live LRCLIB/NetEase/Kugou lookup, in-app lyrics editor |
| Tags | Read and write ID3v2 (MP3), FLAC and Ogg/Opus tags, including artwork; read ID3v1, FLAC, Ogg/Opus and RIFF tags; batch tag editor |
| Metadata | Artwork/metadata lookup through iTunes, Deezer, MusicBrainz, Cover Art Archive and optional Last.fm |
| Statistics | Listening time, plays, top songs/albums/artists, heatmap, busiest day, streaks and averages |
| Customisation | Light/dark/system, Material You dynamic colour, AMOLED black, accent presets, ten now-playing themes, configurable grid and bottom navigation, reorderable home rows and pinned shortcuts |
| Backup | Versioned JSON backup/restore of settings, playlists, favourites, pins and play history; scheduled backups through Android WorkManager or a desktop timer; manual export/import |
| Android surfaces | MediaSession + media notification, Bluetooth/media buttons, Android Auto and Wear OS `MediaBrowserService` library, one home-screen now-playing widget (7 styles now implemented - see the gap list), Chromecast discovery/connect/streaming |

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

Not read or written yet: AAC/M4A `ilst` atoms (playback works, tags fall back
  to path-derived values) and embedded `USLT`/`SYLT` lyric frames. See
  [docs/STATUS.md](docs/STATUS.md).

## Build and run

```bash
export PATH="$HOME/develop/flutter/bin:$PATH"

flutter pub get
flutter run -d linux        # or windows, macos
flutter run -d <android-id>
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
```

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the data flow,
[docs/STATUS.md](docs/STATUS.md) for the implementation matrix,
[docs/OTO_GAP_LIST.md](docs/OTO_GAP_LIST.md) for the 31 remaining gaps against
the decompiled Oto Music 5.1.8, and [docs/GOALS.md](docs/GOALS.md) for the
product goals and acceptance criteria.

## Verification status

Proven on this host:

- `flutter analyze`: no errors, no warnings (only pre-existing `RadioListTile` /
  `onChanged` deprecation infos).
- `flutter test`: 106/106 tests pass.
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
- Audible EQ result (filter chain is applied and unit-tested, but not heard).
- A scheduled background backup firing on a real device.

## App icon

One design ships on every platform. `store/icon/sayuri-icon-v9.svg` is the
source; `tool/render_app_icons.py` (Pillow) renders
`store/icon/sayuri-icon-2048.png` into the Android launcher/adaptive icons,
Linux hicolor sizes, macOS appiconset, Windows `.ico` and the store listings.

## Credits

Sayuri is original work. It uses Flutter, media_kit/libmpv/FFmpeg, Drift,
Riverpod, go_router, flutter_chrome_cast and workmanager under their own
licences. AutoEq-style profile parsing reads user-supplied parametric filters;
the built-in correction curves are written for Sayuri, not copied from a
third-party measurement database.
