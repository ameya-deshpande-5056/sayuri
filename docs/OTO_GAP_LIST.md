# Sayuri vs Oto Music 5.1.8: complete remaining gap list

Comparison of `/home/ameya/sayuri` against the decompiled Oto Music
(`com.piyush.music`, versionName 5.1.8, versionCode 280050108) at
`/home/ameya/oto-music-decompiled`, dated 2026-12-03.

Sources for the Oto side: `AndroidManifest.xml`, `decompiled/sources` (JADX),
`apktool/res`, the decompiler's own `DOCUMENTATION.md`, and Oto's public Play
Store listing (feature claims). Oto's JADX output is obfuscated and partially
stripped (some call sites are missing), so a few items are inferred from its
models, manifest and listing rather than read end-to-end; those are marked
**(inferred)**.

## Verdict

Sayuri reaches Oto on the core player and most premium features, but it is not
1:1 yet. The gaps below are real missing work, not "unverified" items: device
verification is tracked separately in [STATUS.md](STATUS.md).

The most serious ones, in order: **release builds have no INTERNET permission**;
**no runtime permission onboarding** (library/notification may be blocked on
Android 13+); **Cast discovery permissions are missing**; **one widget instead of
seven**; **no playlist import/export**; **sorting only exists for songs**; **no
automatic library scan**; **no pause/resume fade**; **no artist images/info**;
**English only**.

## Gap list

Severity: **S1** breaks a feature on a shipping release, **S2** missing
user-visible feature, **S3** polish/behaviour difference, **S4** internal
durability.

| # | Severity | Gap | Oto implementation | Sayuri today | Fix |
| --- | --- | --- | --- | --- | --- |
| G1 | S1 | No `INTERNET` permission in the main manifest, so release builds cannot reach lyrics/metadata/artwork services | `AndroidManifest.xml` declares `android.permission.INTERNET` in the main manifest | `android/app/src/main/AndroidManifest.xml` has no `INTERNET`; only `debug/` and `profile/` manifests add it, so debug online tests pass while a release build would not | Add `INTERNET` (and `ACCESS_NETWORK_STATE`) to the main manifest, then verify a release APK online lookup |
| G2 | S1 | No runtime permission onboarding; `permission_handler` is in the lockfile but never used in `lib/` | Requests media, notification and Bluetooth permissions in its activities/fragments | No `Permission.*`, `PermissionStatus` or `openAppSettings` call anywhere in `lib/` | Add a first-run permission flow: `READ_MEDIA_AUDIO` (13+)/`READ_EXTERNAL_STORAGE` (≤12), `POST_NOTIFICATIONS`, `BLUETOOTH_CONNECT`; re-request after "Don't ask again" via app settings |
| G3 | S1 | Cast discovery cannot be granted: `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `NEARBY_WIFI_DEVICES`, `ACCESS_LOCAL_NETWORK` are absent | Declares all four plus `BLUETOOTH_CONNECT` | Main manifest has none of them; `flutter_chrome_cast` discovery may find no device on Android 12L+ | Add the permissions with the correct `neverForLocation` flag, request `NEARBY_WIFI_DEVICES` at runtime, test on a real Cast network |
| G4 | S1 | No `POST_NOTIFICATIONS` permission or request, so Android 13+ may never show the media notification | Declares it and asks at runtime | Declares only foreground-service permissions; no notification permission | Add the permission and a runtime request before starting playback |
| G5 | S1 | No automatic/incremental library scan: scanning starts only from Settings/Tools (`scanAll`), no launch scan or background worker | `MusicWorker` syncs the library on app start and on schedule | `library_providers.dart` `scanAll()` is only called from a rescan action; no startup trigger, no scan worker | Scan on first run and on launch when stale (or wire a WorkManager scan), reuse `MediaScanner`, keep upsert/prune semantics |
| G6 | S2 | One home-screen widget instead of seven styles | `WidgetCardColored`, `WidgetMd2`, `WidgetMD3`, `WidgetMD4`, `WidgetMD5`, `WidgetText`, `WidgetTextWithImage` (7 receivers) | Only `SayuriWidgetProvider` + `res/layout/sayuri_widget.xml`; it shows the launcher icon, not the song artwork | Add the missing styles (text-only, text+image, card, MD2–MD5) with their own layouts/metadata; each must drive the same `PlaybackBridge` |
| G7 | S2 | Playlist import/export is incomplete (M3U/M3U8 now implemented; PLS and broader menu coverage remain) | `PlaylistImportViewModel`, import/export actions in the main/list fragments; Play listing: "Import and export playlists" | M3U/M3U8 parsing, path matching, import UI, byte-based export UI and round-trip tests are implemented | Remaining: PLS support and any move/copy menu integration; evidence: `playlist_import_export_test.dart` |
| G8 | S2 | Sorting beyond songs is incomplete | Generic `SortDialog` used across list screens | Songs retain the full sort menu; albums, artists and genres now support name/song-count sorting | Remaining: persisted choices and sorting for folders and playlists; add SQL/order fragments for the remaining list screens |
| G9 | S2 | No pause/resume fade (only crossfade and sleep fade) | `MusicService` has `fadeDurationController` for fade-in/out on pause/resume | `PlayerController.pause()` calls the engine directly; only `Crossfade` fades between tracks, sleep timer fades out | Ramp engine volume on resume/pause with a short configurable fade; cancel it on skip |
| G10 | S2 | No artist images, artist biography or album information | `glide/artist/ArtistImageFetcher`, Last.fm/Wikidata metadata, artist/album info downloaders | `ArtistDetailPage` shows a header built from the first song's artwork; no artist image cache, bio or info fetch; metadata providers stop at candidates/cover art | Add artist image download/cache + a short bio/info section (Last.fm/Wikidata), and an artist editor/selection fallback |
| G11 | S2 | Material You is only "dynamic colour"; no custom Material You palettes | Custom hue/vibrancy/contrast/rainbow/fruit/mono palettes (premium) | `AccentPreset` has four fixed accents (hue, vibrant, monochrome, editorial) plus wallpaper dynamic colour | Add custom palette/tonal generation (hue/contrast presets) and persist the choice |
| G12 | S2 | No theme editor screen | `ThemeFragment` with an inline theme editor | Settings exposes theme mode/accents, but no editor screen | Add a theme editor (preview, accent, palette, AMOLED, now-playing theme, grid) reusing `SettingsController` |
| G13 | S2 | No settings search | `SettingsSearchController` + `SettingsSearchOverlay` (settings/search) | Settings is a static grouped list | Add a search index over setting titles/subtitles and a filtered results screen |
| G14 | S2 | No home shortcut categories | `HomeCategoryDialog` groups home shortcuts into categories | `homePinnedShortcuts` is a flat list | Add categories (create/rename/reorder) and render them as home rows/cards |
| G15 | S2 | No share action (song file, lyrics, tags, playlist) | Shares files (Play listing and menu dialogs) | No `share_plus` (or equivalent) and no share entries in the song/playlist menus | Add share actions to the song/album/playlist menus, sharing the file URI via a FileProvider |
| G16 | S2 | No localization: English only | 24 language splits + `android:localeConfig` | No `flutter_localizations`, ARB files or locale metadata; UI strings are inline English | Extract strings to ARB, add locales and per-app language support |
| G17 | S2 | Tag read/write is narrower: no AAC/M4A atom tags, no WMA/AIFF/APE/WavPack/DSD/TTA tag writing or reading | Native TagLib (`libtaglib.so`, `com.piyush.taglib`) gives tag/metadata/audio-property access across formats (MP4, WMA, AIFF, APE, WV, DSF… as far as TagLib supports) | `TagIO` handles ID3v1/v2.3/2.4, FLAC, Ogg/Opus and RIFF; M4A playback works but tags fall back to path-derived values; no local artwork picking (no `image_picker`/`file_picker`) | Add an atom parser/writer for M4A/MP4, then AIFF/APE/WV/DSF/TTA as practical; add a local image picker for artwork |
| G18 | S1 risk | Tag writes use `dart:io` paths on scoped storage; no `WRITE_EXTERNAL_STORAGE` (≤29)/`requestLegacyExternalStorage`/SAF fallback | Declares both and legacy storage for its TagLib writes | Writes directly to the file path; on Android 10/11+ this may fail outside app-owned folders | Verify on Android 10/11/13; if a write fails, use the Storage Access Framework or MediaStore to obtain a writable URI |
| G19 | S2 | No `RECEIVE_BOOT_COMPLETED`, so scheduled backups may not resume after a reboot | Declares it (plus WorkManager's reschedule receiver) | WorkManager is scheduled but the permission is not declared in the main manifest | Add the permission and verify a backup survives reboot |
| G20 | S3 | No explicit `MODIFY_AUDIO_SETTINGS`/`BROADCAST_STICKY` | Declares both | Not declared | Add if audio effects/volume or sticky media intents need them; verify on device |
| G21 | S2 | Three home rows are missing: `ARTISTS`, `FORGOTTEN_ALBUMS`, `FORGOTTEN_ARTISTS` | `HomeItems` has 22 rows, including ARTISTS, FORGOTTEN_ALBUMS, FORGOTTEN_ARTISTS | `HomeRowKind` has 21 rows but no ARTISTS / FORGOTTEN_ALBUMS / FORGOTTEN_ARTISTS (it adds MOST_PLAYED_SONGS) | Add the three rows and their queries/UI; keep the existing ones |
| G22 | S3 | Recommendation engine is live-only; no listening-mode discovery/retention/cleanup jobs | 7 workers: MusicWorker, AffinityRefresh, CoOccurrenceRefresh, ModeDiscovery, LibraryCleanup, PlayEventRetention, PeriodicBackup; `ListeningModeDao` | `recommendations.dart` computes affinity/co-occurrence locally on read; only a backup worker runs | Add scheduled recomputation and retention/cleanup; add listening modes if they are user-visible in Oto |
| G23 | S4 | Database is schema v1 with no migration history | Room v18, 12 DAOs, migrations | Raw-SQL Drift `schemaVersion = 1` | Introduce migrations and a migration test before shipping schema changes |
| G24 | S3 | External audio files open inside the main app task (`/external` route) | `ExternalPlayerActivity2`, `excludeFromRecents`, own task affinity | MainActivity has `taskAffinity=""` but no separate external player task | Add a lightweight external-player entry (separate task) that uses the same player |
| G25 | S3 | No changelog, donate or premium purchase screens | `ChangelogDialog`, `DonateDialog`, `PremiumDialog`, Play Billing 8.3.0 (`oto_premium`) | About page only; no changelog, no donations, no billing (all premium features are free) | Add a changelog; decide whether to add donations/purchases (billing is monetization, not a feature). If added, gate nothing that is currently free |
| G26 | S3 | Missing lyrics search override and word-level animation | `SetTitleAndArtistToSearchDialog` for custom lyric lookup; `LyricWord`/`AnimatedLyricsView` word animation | Synced panel with auto-scroll and tap-to-seek; no custom title/artist lookup fields; line-level, not word-level, animation | Add the lookup override dialog and optional word-by-word highlighting |
| G27 | S2 | No `android:allowBackup`/data extraction/full-backup rules or `localeConfig` in the app manifest | `allowBackup`, `dataExtractionRules`, `fullBackupContent`, `localeConfig` | Only Sayuri's JSON backup; OS-level backup and per-app language metadata are absent | Add the manifest attributes and exclusion rules for the database/prefs as appropriate |
| G28 | S3 | Android Auto package allowlist/car theme missing; Cast reconnection declarations unverified | Allowlist of `gearhead`/`wearable` in `res/xml/a.xml`, car theme, `MediaIntentReceiver`, `ReconnectionService` | `automotive_app_desc.xml` only; Cast adds `MediaNotificationService` but no reconnection receivers/theme | Add the allowlist, car theme and verify Cast reconnection on a real head unit/TV |
| G29 | S3 | `MUSIC_PLAYER` intent lacks the `APP_MUSIC` category and there is no shortcut trampoline | `MainActivity` has `MUSIC_PLAYER` + `APP_MUSIC`, `ShortcutTrampolineActivity` | `MainActivity` has `MUSIC_PLAYER` but only `DEFAULT`; shortcuts route through the main activity | Add `APP_MUSIC` and decide whether a trampoline is needed for shortcut latency |
| G30 | S3 | No explicit media-button receiver | `MediaButtonIntentReceiver` | Relies on `MediaSessionCompat` handling media buttons; not separately declared | Verify Bluetooth/headset buttons on a device; add a receiver only if the session does not receive them |
| G31 | S3 | No animated icons / letter animations in the editorial theme (Oto advertises "delightful animations, animated icons"; `FallingLetterTextView`) | `FallingLetterTextView` and animated icons | Material transitions only; editorial theme has no falling-letter effect | Optional polish: add the editorial letter animation and animated icon states |

## Confirmed parity (not gaps)

- Universal decoder: Oto's `PlaybackEngine.FFMPEG` with native `libaudiokit.so`
  covers APE, WavPack, DSD/DST, Musepack, TTA, E-AC-3/TrueHD; Sayuri's
  media_kit/libmpv engine covers the same set and is verified by real decoding
  and bundled `libmpv.so` decoder flags.
- Gapless + true dual-deck crossfade (Sayuri integration-tested).
- 10 now-playing themes, including the 5 Oto gates as premium.
- 10/16/32-band equalizer, presets, bass boost, virtualizer (Sayuri applies the
  graph in the decoder's audio-filter chain).
- AutoEq catalogue + parametric import.
- Multiple artists/genres with custom separators and delimiter settings.
- Sleep timer, ReplayGain (track/album + preamp), speed/pitch, pause on duck.
- Custom persistent playlists, pinned items, smart playlists.
- Lyrics: sidecar `.lrc`, synced auto-scroll/tap-to-seek, online LRCLIB/NetEase/
  Kugou lookup, editor. (Sayuri adds LRCLIB; Oto uses NetEase/Kugou.)
- Song tag editor with online metadata + cover download.
- Library folders section, excluded folders, scan dialog.
- 4 launcher shortcuts (search, shuffle, favourites, most played).
- Versioned JSON backup/restore of playlists, pinned items, play events,
  favourites, preferences + WorkManager/desktop periodic backup.
- Listening stats (totals, top songs/albums/artists, heatmap, streak).
- Light/dark/system theme (Oto's battery-saver mode only exists below
  Android 10; Sayuri's `minSdk 28` targets modern Android, so this is not a
  gap on supported devices), AMOLED theme, accent colour, grid size, bottom
  navigation, reorderable home rows, pinned shortcuts.
- Android Auto/Wear `MediaBrowserService`, media notification, widget, Cast
  (Sayuri implemented but not device-verified).

## Oto differences that are deliberate, not gaps

- Oto is a Kotlin/Android-only app; Sayuri targets Android, Linux, Windows and
  macOS.
- Oto's premium is a Play Billing paywall; Sayuri ships every premium feature
  free (billing/donation absence is listed as G25, not as a missing feature).
- Oto uses its own native decoder and native TagLib; Sayuri uses
  media_kit/libmpv and pure Dart tags. Same user-visible formats where both
  support them; TagLib's extra formats are G17.
- Oto has no LRCLIB; Sayuri adds it.
- Oto's Room DB is Android-only; Sayuri uses Drift over SQLite on all targets.

## How to update this list

Close a gap only when the implementation exists and its check passes (unit test,
integration test, or a device check where hardware is required). Record the
evidence next to the item, then update [STATUS.md](STATUS.md) and the README.
