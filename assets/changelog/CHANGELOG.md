# Changelog

## 0.0.4 — 2026-12-08

- Floating popup external audio player (`ExternalPlayerActivity` +
  `ExternalPlayerPage`): translucent dimmed scrim, swipe-down-to-dismiss,
  `300 ms` compact/expanded toggle, custom `InlineSlider` seekbar, `-10s` /
  `+10s` skip controls, format/sample-rate/size chips, and `"Open in Sayuri"`
  handoff to `PlayerController`.
- Horizontally scrolling `MarqueeText` for overflowing titles and artists in
  the Now Playing screen, miniplayers, external popup player, and song details
  header.
- Home screen polish: 4-circle quick actions (`History`, `Favorites`,
  `Most played`, `Shuffle`), arrowed section headers, `124×124` cards, and a
  2×2 `Listening stats` card while keeping the time-of-day greeting.
- Miniplayer & navigation polish: swiping down to dismiss the miniplayer clips
  cleanly beneath the bottom navigation bar; single-back exit on Home without a
  double-back prompt; and fixed a blank media notification after dismissing the
  miniplayer.
- Now Playing `"Show volume slider"` setting (defaults to `false`).
- Fixed Now Playing codec/bitrate telemetry (preserving `>1000 kbps` lossless
  bitrates and normalizing tag-container labels) and added the **Song details**
  bottom sheet with audio specs, file info, and full embedded metadata
  (descriptions/comments, composer, ReplayGain, and custom tags).

## 0.0.3.2 — 2026-12-07

- Release pipeline fixes: pinned `workmanager` (`0.9.2` / `workmanager_apple`
  `0.9.5`) so iOS builds compile on `macos-15` (Xcode 16) without requiring
  iOS 26 SDK APIs; authenticated `api.github.com` release lookups in the
  `nfpm` and `actionlint` steps to avoid 403 rate limits; and omitted
  `flutter-version` on `master` for `windows-11-arm` so it pulls a native
  `arm64` Dart SDK instead of falling back to `x64`.

## 0.0.3.1 — 2026-12-07

- Release pipeline fixes: raised the iOS minimum deployment target to 15.0 so
  `workmanager_apple` and `flutter_chrome_cast` resolve under CocoaPods; fixed
  the Flatpak `appstreamcli compose` failure by shipping the app icon under its
  app id (`com.sayuri.sayuri.png`) and adding the cached icon to the metainfo;
  and made the Windows arm64 job actually build for `windows-arm64` instead of
  defaulting to x64.

## 0.0.3 — 2026-12-07

- Fast library scanning & launch delta sync: Android `MediaStoreScanner` skips
  synchronous thumbnail compression during scans and resolves uncached album
  covers lazily in the background (`resolveArtworkAsync`); desktop/fallback scans
  run tag reads concurrently across worker isolates; single-transaction upserts
  and unmounted-root prune protection preserve all listening stats (`play_count`,
  `last_played`, `is_favorite`, `play_events`).
- Pixel-accurate Now Playing themes: full `Editorial` and `Editorial Blur`
  layouts (header bar, `1:1` hero card, `FallingLetterTitle`, pill transport,
  volume/toggle rail, bottom chips, and animated `MistBackdrop` for lyrics),
  `Material You` / `Material You 2` layouts, `192×192` palette-driven backdrops
  (`Colored`, `Gradient`, `Blur`, `Gradient Blur`, `Glow`, `Shimmer`), and
  `AnimatedPlayPauseIcon` vector morphing.
- Pixel-accurate 1:1 UI surfaces: `SleepTimerDial` (`248×248` dial, `−5/+5 min`
  pills, stacked `28dp`/`10dp` switch cards), `StatsPage` (`24dp` cards,
  `40dp` pill segmented control, `7×6` `34dp` heatmap, `56×56` stat rings),
  `DetailHeader` (`56%` album cover / `1:0.95` artist hero), `HomePage` circular
  shortcuts & tall smart-playlist tiles, `MiniPlayer`, `OtoFastScroller`, and
  `SongTile`.
- Landscape two-pane Now Playing and Detail layouts plus `sw600dp` tablet
  `NavigationRail` and adaptive grid scaling.
- 7-style home-screen widget parity across Android, iOS, and macOS (`SayuriWidgetBundle`).
- Back-navigation & lifecycle stability: root double-back backgrounds the task
  (`moveTaskToBack`) instead of killing playback; `MediaKitEngine.dispose()`
  clears the libmpv wakeup callback synchronously on teardown.
- Artist & genre delimiter fixes: `,;` defaults preserve stylized artist names
  (e.g. `+a/Alfakyun.`, `MYTH&ROID`), `\/` / `\&` escaping, case-insensitive DB
  bucketing, multi-artist/genre picker dialogs (`openArtistPicker` /
  `openGenrePicker`), and *Always navigate to first artist* setting.
- Artwork pager stays synced to the active track after viewing and dismissing lyrics,
  and bounded `imageCache` (`250` items / `64 MiB`) keeps scrolling smooth on
  low-end devices.

## 0.0.2 — 2026-12-07

- Global sliding player overlay with smooth expand/dismiss and swipe gestures,
  updated queue sheet, and a new `materialYou2` Now Playing theme.
- Fast Android `MediaStoreScanner` and batch tag reading in `TagIO`, plus
  seeking FLAC/Ogg/ID3v2/RIFF tag readers and streaming Ogg tag writes.
- Content-keyed `ArtworkCache` with background-isolate cover downscaling and
  orphan cleanup, and `EngineRegistry` player disposal on app exit.
- `OtoFastScroller` across library lists, dynamic grid layouts, Home quick
  actions, customizable shortcut categories, dedicated search page, and
  equalizer rotary controls.
- Refreshed Android home-screen widget layouts (`md2`–`md5`, `text_only`),
  in-app widget preview, and native media-session favorite action.
- Deferred Android 13+ runtime permission requests until after the first frame,
  improved lyrics provider error handling, and expanded test coverage.

## 0.0.1 — 2026-12-04

- First public build of Sayuri for Android, iOS, Linux, Windows and macOS.
- One player for every surface: speaker, headphones, Bluetooth, notification,
  lock screen, Android Auto, Wear OS, widgets and Chromecast.
- Universal libmpv/FFmpeg decoding, including APE, WavPack, DSD, TTA, Musepack,
  ALAC, E-AC-3 and TrueHD.
- Gapless playback and true dual-deck crossfade.
- 10/16/32-band equalizer with presets, bass boost, virtualizer and AutoEq
  profile import.
- Lyrics from sidecar `.lrc`, embedded tags and LRCLIB/NetEase/Kugou, with an
  in-app editor and per-track search override.
- Tag reading and writing for MP3 (ID3v2), FLAC, Ogg/Opus and M4A/MP4, with
  artwork assignment from a file or an online provider.
- M3U/M3U8 and PLS playlist import and export.
- Listening statistics, smart playlists, scheduled JSON backups.
- Automatic library scan on launch and a manual rescan in Settings.
- iOS/macOS WidgetKit now-playing widgets and Windows transport controls.