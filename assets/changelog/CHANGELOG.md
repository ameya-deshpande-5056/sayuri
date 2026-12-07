# Changelog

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