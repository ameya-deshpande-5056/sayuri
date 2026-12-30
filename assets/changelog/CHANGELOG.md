# Changelog

## 0.1.0 — 2026-12-30

- **Android playback & notification reliability:** Wired `AudioFocusRequest` and `ACTION_AUDIO_BECOMING_NOISY` in `PlaybackService.kt` → `PlaybackBridge` → `PlayerController` so incoming calls, other media apps, and headphone/Bluetooth disconnects pause or duck playback on the default libmpv engine. Fixed notification disappearance by restarting `PlaybackService` via `startForegroundService()` if killed, retaining foreground state across pauses and track transitions, checking `NotificationManager.activeNotifications`, and re-posting after `POST_NOTIFICATIONS` is granted.
- **Live device media volume sync:** Added a `Settings.System` `ContentObserver`, `RECEIVER_EXPORTED` volume broadcast receiver, `onResume()` push, quantized `setSystemVolume` return value, and `_VolumeSlider` lifecycle refresh so the Now Playing volume slider always reflects the live device media volume.
- **Playback engine & queue persistence:** Added pre-warmed dual-deck gapless playback, lazy queue/index/repeat/shuffle/position persistence across restarts (`sayuri.queue.v1`), `_loadToken` race guards, `_loaded = song` crossfade listen attribution, `_crossfadeUpdating` re-entrancy guard, and deduplicated `_recordListen()`.
- **Data safety & performance:** Made `BackupService.restore()` transactional, preserved original `playedAt` timestamps, deduplicated playlists and play events, awaited `folderRules`, and wrote backups atomically via `.tmp` + rename. Fixed separator-aware prefix matching in `MediaScanner._prune()` (`/music` no longer touches `/music2`), eliminated the N+1 query in `SayuriDatabase.albums()` (7.4 s → 270 ms at 50k tracks), narrowed scanner pruning queries, stored missing ReplayGain tags as SQL `NULL`, and updated Android Auto Backup XML rules to `domain="file"`.
- **Lyrics & metadata:** Added `Referer`/`Origin`/`Accept` headers to `NeteaseProvider` and `KugouProvider`, surfaced structured fallback provider errors (`providerErrors` / `providerErrorSummary`), added an enable/disable & drag-reorderable **Lyrics providers** picker in Settings, URL-encoded Last.fm API keys in `track.getInfo`, hardened artwork backfill caching (content-keyed names, 10 MiB cap, image magic-byte check, atomic writes), and replaced the hardcoded crash reporter version with `loadAppVersion()`.
- **Cross-platform media surfaces & packaging:** Added a native Linux GDBus MPRIS2 service (`org.mpris.MediaPlayer2.sayuri`) driving `PlayerController`, updated Flatpak packaging (`:rw` music/download mounts, `--own-name=org.mpris.MediaPlayer2.sayuri`, `LD_LIBRARY_PATH` wrapper, and CI `libmpv.so.2` staging), marshaled Windows SMTC callbacks onto the Win32 main thread via `::PostMessage`, and added macOS sandbox entitlements plus security-scoped bookmark persistence (`SayuriBookmarksBridge` / `macosBookmarkSyncProvider`).
- **Playlists, UX & accessibility:** URL-decoded `file://` URIs and batched path lookups in `PlaylistImportExport`. Converted Home rows, Playlist tracks (`SliverReorderableList`), Shortcut categories, and Lyrics providers to scrollable drag-handle reordering matching `QueueSheet`. Added `Semantics` annotations on `SleepTimerDial` and `InlineSlider`, global desktop keyboard shortcuts, and `MiniPlayer` `.select()` rebuild narrowing.
- **Permissions, licensing & docs:** Fixed Android `PermissionRuntime` to check `status.isPermanentlyDenied` and persist `onboarded` after onboarding prompts complete. Added MIT `LICENSE`, `THIRD_PARTY_NOTICES.md`, `docs/DEPENDENCY_MIGRATION.md`, and expanded unit-test coverage (`434` tests).

## 0.0.9 — 2026-12-26

- **Android 12+ foreground service crash fix:** Guarded `PlaybackService.startForeground()` against `ForegroundServiceStartNotAllowedException` (`mAllowStartForeground == false`) when playback starts or resumes from the background, falling back to `NotificationManager.notify()`, avoiding per-second retry spam, retrying promotion on `MainActivity.onResume()`, and handling transient errors on fire-and-forget `state` channel pushes.
- **libmpv isolate-teardown abort fix (media-kit#1477):** Added `SyncShutdownEngine` and synchronous `EngineRegistry.shutdownNow()`, wired to `AppLifecycleListener.onDetach`, so `FfmpegAudioEngine` immediately clears libmpv's wakeup callback (`mpv_set_wakeup_callback(ctx, nullptr, nullptr)`) and sends `quit` before the Dart VM deletes FFI callback trampolines.

## 0.0.8 — 2026-12-18

- **Oto Music Settings 1:1 parity:** Redesigned `Library` (`Multiple artists/genres support`, interactive *Where do we split?* symbol & word delimiter sheets with live preview, `Hidden folders` blacklist sheet, and bar-thumb `Duration range` slider), `Playlists` (`Playlist export path` and `Last added` / `Recently played` interval sheets), `Images` (`Cache images`, `Use MediaStore provided artwork`, `Auto download metadata` sheet, `Lockscreen album art` / `Blur album cover`), `Audio` (`Fade music on play / pause`, `Crossfade`, `Playback engine`, `EQ Band Count`, `ReplayGain` mode & preamp dialog), `Backup & restore` (manual export/restore + automatic frequency & folder), and `Equalizer` (dashed dB grid, stadium preset pills, `AUTO EQ` `Select headphones` sheet, and DSP bar sliders).
- **Home screen & navigation:** Added the 3-card scrollable hero row (`Morning/Afternoon/Evening/Night Mix` clock dial, `For You Now` ripple orb, `Rediscover` vinyl), `Daily mixes` orbital artwork, 2-row song pill grids (`On repeat`, `Top tracks`, `Recently added songs`), coverflow-style `Top albums` carousel, `Recently played albums` play overlays, `Listening stats` `Xh Ym` formatting, `/home-section` list/grid views on header `→` taps, and full `Manage home rows` order/visibility wiring (`HomeRowKind.forYou`, `HomeRowKind.shortcuts`, and `AppSettings.fromJson` order preservation).
- **What's new & Queue:** Added block and inline Markdown parsing (`**bold**`, `*italic*`, `` `code` ``, `[links](url)`, subheadings, prose, wrapped bullets) to `ChangelogPage`, and wired swipe-up from the expanded Now Playing screen to `QueueSheet` with smooth sheet transitions and `Jump to current` scrolling.

## 0.0.7 — 2026-12-10

- **Playback & Android media session:** Fixed `PlayerController._syncFromEngine` latching `playing = false` during track load/buffering, throttled Android `MethodChannel` state pushes to event-driven + 1 Hz position ticks, cached blurred artwork and dominant color in `MainActivity`, fixed `PlaybackService` startup race and notification swipe-away dismissal, and added `notifyChildrenChanged` for Android Auto / Wear OS.
- **Crossfade & fade timers:** Added synchronous `_crossfadeStarting` and `_advancing` guards, cancelled crossfade on `jumpToIndex`/`removeFromQueue`, made `_fadeTimerRamp` await a `Completer` safely, and synced `PlayQueue` metadata/favourites with `libraryRevisionProvider`.
- **Bulk operations & database:** Added transactional batch `setFavorites`, `setSongsBlacklisted`, `removeSongsByPaths`, and `LibraryActions.blacklistAlbum` (single refresh per batch), wrapped `addToPlaylist` in a transaction, chunked `songsByIds` at 900 IDs, fixed Android 11+ `deleteMediaFile` `RESULT_OK` handling, added batch `deleteMediaFiles`, and batched `forgottenAlbumsProvider`.
- **Album, artist & genre flows:** Added grouped `AlbumMenuSheet` (with `Edit album tags` and `Blacklist album`), `ArtistMenuSheet`, `GenreMenuSheet`, dedicated album-mode `TagEditorPage`, 3-dot + play buttons on album cards, and long-press multi-selection on `AlbumsPage`, `ArtistsPage`, `AlbumDetailPage`, `ArtistDetailPage`, `GenreDetailPage`, and `PlaylistDetailPage`.
- **1:1 Oto UI parity:** Updated `SayuriDrawer` (hero now-playing header, counts, `360dp` clamped width, `28dp` right radius), `SettingsPage` (4-category grouped cards + `Find a setting` pill), `Themes & Colors` (7 palette tabs with two-tone donut swatches), `Now playing` (horizontal miniature theme picker + `Show song info` toggle), `Customization` (`Tab bar` & `Home rows` slot editors + `Show See all button` wired to `HomePage`), `PreampDialog` (`-15..+15 dB` in `0.2 dB` steps), `Editorial` deep album-tinted backdrop, `Material You` squiggly seekbar, and illuminated active states for Shuffle, Repeat, Favorite, Sleep timer, and Lyrics.

## 0.0.6 — 2026-12-08

- Enhanced playback and artwork handling with batch updates and UI improvements
- Android: updated MainActivity and PlaybackService for new playback flow
- Database: schema enhancements and batch operations
- Library: improved artwork handling, folder scan, and batch updates
- Widgets: fast scroller and home page improvements
- Home page: enhanced album/artist browsing
- Library providers: updated for new playback architecture
- Player: improved native media session handling
- Sliding player overlay: UI refinements
- Playlists: minor updates
- Tests: marquee text test coverage added

## 0.0.5 — 2026-12-08

Every row of the Oto Music 5.1.8 gap register is now closed, and each one was
re-audited against the APK's own classes and string ids (the audit table,
citations and the device-only steps live in `docs/OTO_GAP_LIST.md`).

- Localisation: `flutter_localizations` + ARB catalogues for **English, Hindi and
  Spanish**, a per-app language override (System default), and localised shell
  navigation and Settings section titles.
- Library: duration range filter, Album artists page with an **Include singles**
  toggle, custom artwork for albums/artists/playlists, **Delete from device**
  with a scoped-storage consent request, playlist **Remove duplicate songs**,
  **Save queue as playlist**, and Android MediaStore playlist import.
- Schema v3 (composer, release type, artwork overrides) with a migration test
  that upgrades a real v1 database file through v2 and v3.
- Lyrics: TTML parsing (word spans, frame timestamps, `ttm:role="x-bg"`
  background vocals) and `.ttml` sidecars rendered under the main line.
- Now Playing: **14 themes**, including the new Expressive, Liquid, Mist and
  Material You 2 backdrops.
- Home: Daily Mix One–Six plus a Morning/Afternoon/Evening/Late-night mix, with
  Oto's own labels, and configurable Last-added / Recently-played windows.
- Tags: Composer and Release type everywhere (ID3, Vorbis, MP4), and a
  side-by-side "Yours vs Source" merge sheet for online lookups.
- Metadata: Wikidata artist images (`wdt:P18`, https rewrite), an Oto-style
  Always / Wi-Fi only / Never download mode, and automatic missing-artwork
  backfill after a scan.
- Playback: 0–12 dB volume boost with a look-ahead limiter, 0–1000 bass and
  virtualizer scales, lock pitch to speed, a separate preamp for tracks without
  ReplayGain, auto-play on headset connect, keep-shuffle across queues,
  optional mini-player previous/next buttons, lock-screen artwork and blur
  toggles, and Cast sessions that rejoin a dropped receiver (3 attempts, 2 s
  backoff) instead of falling back to the phone immediately.
- Diagnostics: opt-in crash reports (Oto's `acra.enable` default of off) written
  under `crash_logs/` with ten-file retention, surfaced on the next launch.
- Responsive layouts: shared 600/720 dp breakpoints, a navigation rail and wider
  grids, and two-pane landscape Now Playing and detail screens.
- iOS: the widget extension's embed phase is ordered ahead of Flutter's "Thin
  Binary" phase so Xcode no longer reports "Cycle inside Runner"; the IPA job
  now builds and uploads `Sayuri-<version>-ios-unsigned.ipa`.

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