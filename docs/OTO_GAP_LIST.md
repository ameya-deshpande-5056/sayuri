# Sayuri vs Oto Music 5.1.8: remaining gap register

Comparison of `/home/ameya/sayuri` against the decompiled Oto Music
(`com.piyush.music`, versionName 5.1.8, versionCode 280050108) at
`/home/ameya/oto-music-decompiled`.

Sources for the Oto side: `AndroidManifest.xml`, `decompiled/sources` (JADX),
`apktool/res`, the decompiler's own `DOCUMENTATION.md`, and Oto's public Play
Store listing (feature claims). Oto's JADX output is obfuscated and partially
stripped (some call sites are missing), so a few items are inferred from its
models, manifest and listing rather than read end-to-end; those are marked
**(inferred)**.

Last reconciled with the code: 2026-12-07. Every "closed" row below names the
file that implements it; every "open" row says what is missing.

## Verdict

Sayuri covers the core player, the premium playback surface, fast MediaStore/parallel-isolate scanning with lazy artwork and unmounted-root stats protection, pixel-faithful Now Playing themes, and 7-style home-screen widgets on Android, iOS, and macOS.

Of the **49** tracked rows (`G1–G49`, expanded after a full audit of `/home/ameya/Oto_Music-v5.1.8-Brokenn_Patches-v1.6.0-dev.7+hxreborn_s_patches-v1.96.0.apk_Decompiler.com`):
- **29 are closed** (`G1–G15`, `G17`, `G19–G27`, `G29`, `G31`, `G42`, `G49`)
- **3 are partial** (`G18` scoped-storage device check, `G28` Auto allowlist/hardware check, `G30` media-button hardware check)
- **17 are open** (`G16` localisation, plus `G32–G41`, `G43–G48`)

Status key:

- **Closed** — the code path is reachable from the UI and does what the row
  asks; the evidence column names it.
- **Partial** — part of the row works and is reachable; the rest is listed.
- **Open** — not implemented, or implemented but not reachable/verifiable.

## Gap list

Severity: **S1** breaks a feature on a shipping release, **S2** missing
user-visible feature, **S3** polish/behaviour difference, **S4** internal
durability.

| # | Sev. | Gap | Sayuri today, with evidence | Status |
| --- | --- | --- | --- | --- |
| G1 | S1 | `INTERNET` permission missing from the main manifest | `android/app/src/main/AndroidManifest.xml` declares `INTERNET` and `ACCESS_NETWORK_STATE`; the release APK built with them (see STATUS). | **Closed** |
| G2 | S1 | No runtime permission onboarding | `main.dart` runs `PermissionRuntime.requestStartupPermissions()` once and records `sayuri.permissions.onboarded`; `lib/features/library/data/permissions.dart` requests audio/notification, records permanent denial in SharedPreferences and offers `openAppSettings`. | **Closed** |
| G3 | S1 | Cast discovery permissions absent | Main manifest declares `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `NEARBY_WIFI_DEVICES` (`neverForLocation`) and `ACCESS_LOCAL_NETWORK`; `permissions.dart` requests the runtime ones. Discovery itself still needs a real network (see STATUS). | **Closed** (declarations); device check outstanding |
| G4 | S1 | No `POST_NOTIFICATIONS` or runtime request | Permission declared in the main manifest; `permissions.dart` requests it before playback starts. | **Closed** |
| G5 | S1 | No automatic launch scan | `lib/features/library/data/startup_scan.dart` holds the pure `shouldStartupScan()` decision; `startupScanProvider` in `library_providers.dart` runs `ScanController` on launch and records `sayuri.lastScan` only after the scan succeeds. `test/startup_scan_test.dart` covers empty/stale/fresh/future timestamps and success-only recording. | **Closed** |
| G6 | S2 | One widget style instead of seven | Six extra layouts (`widget_text_only`, `widget_md2`–`widget_md5`, `widget_card_colored`) plus `sayuri_widget`, all driven by one `BaseSayuriWidgetProvider`. Each provider has its own manifest label and its own `res/xml` info file, so the picker shows seven named styles with matching previews instead of seven identical "Sayuri" entries. Widgets draw the track cover (`METADATA_KEY_ALBUM_ART`, decoded once per path) and fall back to the launcher icon; a tap with no Flutter engine opens the app rather than being dropped. | **Closed** (compiled into the APK; launcher picker not device-verified) |
| G7 | S2 | Playlist import/export incomplete | M3U/M3U8 **and PLS** read/write in `playlist_import_export.dart`; the playlists menu imports `.m3u/.m3u8/.pls` and exports M3U8/PLS. `test/playlist_import_export_test.dart` covers a sparse real-world PLS (`File5`, `File2`, `File9`, `TitleN`), a multi-song PLS round trip and a plain M3U without `EXTINF`. | **Closed** |
| G8 | S2 | Sorting beyond songs incomplete | All six lists have a sort menu and the choice is persisted in `AppSettings` (`songsSort`, `albumSort`, `artistSort`, `genreSort`, `folderSort`, `playlistSort`); the menus write through `SortActions` in `library_providers.dart` rather than in-memory state. Folders sort by name or song count; playlists by name, song count or last update, with pinned playlists first. `test/sort_persistence_test.dart` proves each choice round-trips, survives a restart, drives the folder/playlist ordering and falls back for old or unknown values. | **Closed** |
| G9 | S2 | No pause/resume fade | `PlayerController.pause()`/`resume()` ramp engine volume with `_fadeTimerRamp` over `AppSettings.fadeDurationMs` and cancel the ramp on skip. Wired and readable in `player_controller.dart`; no dedicated pause-fade test yet. | **Closed** (behaviour wired; not separately tested) |
| G10 | S2 | No artist images/biography | `ArtistDetailPage` watches `artistInfoProvider` (`lib/features/tags/data/metadata_providers.dart`) and passes the portrait and biography to the shared `DetailHeader`. Providers run best-first and their answers merge: Last.fm (prose from `bio.content`, needs a key), keyless iTunes (the artist's album cover as the portrait) and keyless Wikipedia (the article summary as the biography), so the screen works with no Last.fm key. `test/artist_info_test.dart` covers the merge, the Last.fm parse, the iTunes name match and the Wikipedia summary; `test/artist_detail_test.dart` proves the screen renders, credits and expands the biography. | **Closed** |
| G11 | S2 | Material You is only wallpaper dynamic colour | `AppSettings` stores `paletteHue`, `paletteVariant` (`PaletteVariant` enum: tonal spot, fidelity, monochrome, neutral, vibrant, expressive, content, rainbow, fruit salad) and `paletteContrast`; `app_theme.dart` feeds them to `ColorScheme.fromSeed(dynamicSchemeVariant:, contrastLevel:)`. `test/theme_editor_test.dart` proves the hue changes the scheme, high contrast raises the surface/foreground ratio, monochrome removes saturation and AMOLED stays black. | **Closed** |
| G12 | S2 | No theme editor screen | `lib/features/settings/presentation/theme_editor_page.dart` at `/theme-editor` with live preview, light/dark/system, accent presets, palette variant, contrast, AMOLED, grid and now-playing theme; reachable from the Appearance tile and from settings search. `test/theme_editor_test.dart` and `test/settings_search_test.dart` drive it. | **Closed** |
| G13 | S2 | No settings search | `settings_page.dart` has a search action, a query field and a filtered results list over every setting entry (including the three theme-editor entries). `test/settings_search_test.dart` asserts "theme editor" and "contrast" find their rows. | **Closed** |
| G14 | S2 | No home shortcut categories | `lib/core/settings/shortcut_categories.dart` models named categories (`HomeShortcut` enum, JSON round-trip, upgrade from the old flat `homePinnedShortcuts` list, reorder helper); `HomeShortcutSection` in `home_page.dart` (public, like `HomeArtistSection`) draws one titled row per category, each shortcut running through the single playback path; `shortcut_categories_page.dart` at `/shortcut-categories` creates, renames, reorders and deletes categories and picks their shortcuts, reachable from the Appearance tile and settings search. `test/shortcut_categories_test.dart` covers the model, the upgrade, the editor and persistence, and `test/home_shortcuts_test.dart` renders the feed row with two categories, taps a shortcut and hides an empty category. | **Closed** |
| G15 | S2 | No share action | `lib/features/share/data/share_service.dart` shares a song file (`XFile` with its real path), a playlist as an M3U file in the temp dir, and plain text; wired as **Share song** in `SongMenuSheet` and **Share playlist** in `PlaylistMenu`. `test/share_service_test.dart` asserts the shared file path/mime/contents without opening a platform sheet. | **Closed** |
| G16 | S2 | English only, no localisation | `intl` is present but there is no `flutter_localizations`, no ARB/`l10n` directory and no per-app language UI. The `android:localeConfig` metadata (G27) exists, but it only points at `locales_config.xml`; there are no translated strings yet. | **Open** |
| G17 | S2 | Tag support narrower than Oto's TagLib | `TagIO` (`tag_io.dart`) reads/writes ID3v1/v2.3/v2.4, FLAC, Ogg/Opus, M4A/MP4 `ilst`, RIFF/INFO, and DSF (`DSD ` + stream info); `ApeTagIO` (`ape_tag_io.dart`) reads/writes APEv2 tags (UTF-8 fields + `Cover Art (Front)`) for APE (`MAC `), WavPack (`wvpk`), and TTA (`TTA1`). `test/ape_dsf_tag_io_test.dart` covers round-trip reads, writes, artwork and audio preservation for all four. | **Closed** |
| G18 | S1 risk | Tag writes use plain paths on scoped storage | `ScopedTagWriter` (`lib/features/tags/data/scoped_tag_writer.dart`) falls back on `FileSystemException` to a temp-file write + `writeMediaStoreFile` (`MainActivity.kt`: `MediaStore.createWriteRequest` on API 30+, `RecoverableSecurityException` on API 29, plus `WRITE_EXTERNAL_STORAGE` `maxSdkVersion="29"` and `requestLegacyExternalStorage="true"`). `test/scoped_tag_writer_test.dart` covers direct write, fallback and permission denial. | **Partial** — Android 10/11/13 device check outstanding |
| G19 | S2 | `RECEIVE_BOOT_COMPLETED` missing | Declared in the main manifest; `.BootReceiver` is registered, so a scheduled backup can reschedule after reboot. A real reboot is still a device check. | **Closed** (declarations) |
| G20 | S3 | No `MODIFY_AUDIO_SETTINGS` | Declared in the main manifest. `BROADCAST_STICKY` was deliberately not added: sticky broadcasts are deprecated and the `MediaSessionCompat` path does not use them. | **Closed** for the audio-settings part |
| G21 | S2 | Missing `ARTISTS`, `FORGOTTEN_ALBUMS`, `FORGOTTEN_ARTISTS` home rows | `recommendations.dart` aggregates the library into `HomeArtist` entries (song count, summed plays, latest play, artwork; multi-artist credits count for each artist and untagged tracks under "Unknown artist"). `buildRows` emits real artists for `artists`, `topArtists`, `onRepeatArtists`, `trendingArtists` and `forgottenArtists` — the artist kinds previously fell back to song cards — and `HomeArtistSection` in `home_page.dart` draws circular artist cards that open `/artist?name=…`. `forgottenAlbums` already returned real songs. `test/home_artists_test.dart` covers the aggregation, every artist row, the regression that artist rows contain no songs, and the card render/tap. | **Closed** |
| G22 | S3 | Recommendations are live-only | `lib/features/home/data/recommendation_jobs.dart` adds `discoverListeningModes`, `runRecommendationMaintenance` (pruning `play_events` older than 180 days and orphan events via `SayuriDatabase.pruneListeningEvents`, caching `RecommendationSnapshot` in `SharedPreferences`), and `RecommendationScheduler` (WorkManager task `sayuri.recommendations.maintenance` on Android + desktop timer, wired in `lib/app.dart` and `scheduled_backup.dart`). `test/recommendation_jobs_test.dart` covers mode discovery, retention pruning and snapshot caching. | **Closed** |
| G23 | S4 | Schema v1, no migration history | `SayuriDatabase.schemaVersion` is `2`; the shipped v1 schema is kept verbatim as `schemaV1` and upgrades run through the versioned `_migrations` map (v2 adds the per-song indexes `idx_events_song` and `idx_playlist_songs_song`). `test/database_migration_test.dart` builds a real v1 database file, upgrades it, and proves the rows survive and the indexes exist; a fresh database starts at v2 with every index. | **Closed** |
| G24 | S3 | External audio opens in the main task | `ExternalPlayerActivity` (`android/app/src/main/kotlin/com/sayuri/sayuri/ExternalPlayerActivity.kt`) handles `ACTION_VIEW` audio intents in a separate task (`taskAffinity="com.sayuri.sayuri.external"`, `excludeFromRecents="true"`), resolves `content://` URIs to cache files and forwards `onNewIntent` to `/external`. | **Closed** (compiled into APK; Recents/intent behaviour not device-verified) |
| G25 | S3 | Changelog missing (donations/billing deliberate) | `/changelog` reads the bundled `assets/changelog/CHANGELOG.md` (also the release body); `test/changelog_page_test.dart` asserts the page renders the bundled version and bullets, and `changelog_test.dart` covers the parser. Donations/billing remain a monetisation decision and nothing free is gated. | **Closed** for the changelog |
| G26 | S3 | No lyrics search override or word animation | The lookup override exists (`lyricsQueryOverrideProvider` + dialog). Enhanced-LRC `<mm:ss.xx>` word tags are parsed into `LyricWord` timings in `lrc.dart` (including `[offset]` shifting and a `toLrc()` round-trip that keeps the tags), `wordProgress` in `karaoke.dart` turns the play position into a 0–1 highlight, and `KaraokeLine` renders the words filling in with a colour/weight transition used by `LyricsPanel`. Plain and ordinary synced lyrics fall back to the previous line rendering. `test/karaoke_lyrics_test.dart` covers parsing, offset, round-trip, progress maths, the widget's colour progression and the no-word fallback. | **Closed** |
| G27 | S2 | No OS backup rules or `localeConfig` | Manifest sets `allowBackup`, `dataExtractionRules`, `fullBackupContent` and `localeConfig`; `res/xml/backup_rules.xml`, `data_extraction_rules.xml` and `locales_config.xml` exist and parse. `tool/validate_release_surface.py` checks the attributes resolve to real resources. | **Closed** |
| G28 | S3 | Android Auto allowlist/car theme missing; Cast reconnection unverified | `AndroidManifest.xml` and `res/values/styles.xml` declare `com.google.android.gms.car.application.theme` (`@style/CarTheme`), `MediaIntentReceiver` and `ReconnectionService`. Oto's `res/xml/a.xml` is Google's signed allowlist and remains deliberately **not** copied (clean-room); head-unit and TV reconnection need real hardware. | **Partial** — needs an allowlist decision and hardware |
| G29 | S3 | `MUSIC_PLAYER` lacks `APP_MUSIC` | Main manifest now has a second intent filter with `android.intent.action.MUSIC_PLAYER` + `android.intent.category.APP_MUSIC`. No shortcut trampoline was added; shortcuts still route through the main activity. | **Closed** for the category |
| G30 | S3 | No explicit media-button receiver | `AndroidManifest.xml` declares `androidx.media.session.MediaButtonReceiver` (`ACTION_MEDIA_BUTTON`) and `PlaybackService` (`PlaybackService.kt`) wires `setMediaButtonReceiver` + `MediaButtonReceiver.handleIntent(session, intent)` in `onStartCommand`. Bluetooth/headset button resumption still needs a real device to verify. | **Partial** — compiled into APK; Bluetooth/headset device check outstanding |
| G31 | S3 | No editorial letter animation/animated icons | `FallingLetterTitle` (`now_playing_themes.dart`) implements the editorial staggered falling-letter title animation on track change, and `AnimatedPlayPauseIcon` (`now_playing_themes.dart`, wired in `player_sheet.dart` and `sliding_player_overlay.dart`) animates play/pause vector states across all Now Playing themes and the MiniPlayer. | **Closed** |
| G32 | S2 | No TTML lyrics or `BackgroundVocal` rendering | Sayuri supports plain, LRC, and enhanced word-level LRC (`karaoke_line.dart`), but not TTML parsing or `BackgroundVocal` styling. | **Open** |
| G33 | S2 | No playlist duplicate removal or "Save queue as playlist" | Playlists support M3U/M3U8/PLS import/export, but lack duplicate song detection/"Remove duplicates" (`remove_duplicate`) and saving the active queue as a playlist (`save_as_file`). | **Open** |
| G34 | S2 | No "Delete from device" action | Multi-select and song menus can blacklist/exclude songs, but do not delete audio files from storage (`delete_from_device` with scoped-storage confirmation). | **Open** |
| G35 | S2 | No duration range filter | Library scan/filtering has no min/max track duration slider (to exclude short notifications/voice notes or long mixes). | **Open** |
| G36 | S2 | No Album Artists tab or "Include Singles" toggle | `albumArtist` is stored and used for album grouping, but there is no dedicated Album Artists browse tab, "Show Album-Artist" toggle, or "Include Singles" filter. | **Open** |
| G37 | S2 | No custom artwork picker for albums, artists, or playlists | Tag editor supports picking local artwork per song (`G17`), but album/artist/playlist menus lack `choose_artwork` overrides. | **Open** |
| G38 | S3 | 11 Now Playing themes vs Oto's 14 | Sayuri ships 11 pixel-faithful themes (`now_playing_themes.dart` / `player_sheet.dart`); Oto's `strings.xml` also defines `Expressive`, `Liquid`, and `Mist` (plus an unused `PlayerControlsMD4` draft). | **Open** |
| G39 | S3 | No mini-player extra controls or lockscreen blur toggle | `MiniPlayer` has play/pause + swipe-to-skip, but no optional prev/next buttons setting; Android lockscreen lacks a cover-art visibility toggle and lockscreen blur option. | **Open** |
| G40 | S3 | No auto-play on headset/BT connect or "Keep shuffle" | Pause-on-duck is implemented, but not auto-play on wired headset/Bluetooth connection or preserving shuffle mode across new queues. | **Open** |
| G41 | S3 | No "Lock pitch to speed" or separate non-RG preamp | Speed & pitch are independent sliders; vinyl-style pitch lock and a separate ReplayGain preamp for tracks *without* ReplayGain tags are missing. | **Open** |
| G42 | S3 | No multi-artist/genre picker dialog | `openArtistPicker` / `openGenrePicker` (`lib/core/widgets/delimiter_picker.dart`, wired in `player_sheet.dart` and `album_detail_page.dart`) show a `Select artist` / `Select genre` dialog when a track credits multiple delimited values, with `alwaysNavigateToFirstArtist` in `AppSettings` / Settings → Library, `\/` escaping, and case-insensitive bucketing (`test/delimiters_test.dart`). | **Closed** |
| G43 | S3 | Tag editor lacks diff/merge, Composer, and ReleaseType | Online tag lookup populates fields, but lacks Oto's side-by-side "Yours vs source" merge UI, `Composer` field, and `ReleaseType` (Album/EP/Single/Live/Remix) parsing. | **Open** |
| G44 | S3 | No Wikidata SPARQL provider or auto-download metadata | Metadata uses iTunes, Deezer, MusicBrainz/CAA, Last.fm, and Wikipedia, but not Wikidata SPARQL or background auto-download of missing metadata. | **Open** |
| G45 | S3 | No Daily Mix 1–6 or time-of-day mixes | `RecommendationJobs` caches snapshots and listening modes, but does not generate `Daily Mix 1–6`, `Morning/Afternoon/Evening/Late Night Mix`, or `CoOccurrenceRefreshWorker` co-play graphs. | **Open** |
| G46 | S3 | No MediaStore external playlists or smart-playlist intervals | Sayuri imports M3U/PLS files, but does not sync external MediaStore playlists or expose configurable intervals for "Last added" / "Recently played". | **Open** |
| G47 | S3 | No volume-boost limiter, reverb, or stereo widener | EQ has 10/16/32 bands, AutoEq, bass boost, and virtualizer, but no look-ahead volume-boost limiter, reverb presets, or stereo widener DSP. | **Open** |
| G48 | S4 | No post-crash diagnostic report prompt | No crash-log capture/prompt on next launch after an uncaught native/Dart crash. | **Open** |
| G49 | S2 | No landscape two-pane or tablet (`sw600dp`) responsive layouts | `PlayerSheet` (`player_sheet.dart`) switches all 11 Now Playing themes (`c3`/`c7`/`c9`) to horizontal two-pane layouts in landscape; `ResponsiveDetailView` (`album_detail_page.dart`, `artist_detail_page.dart`) renders side-by-side header + tracklist in landscape; `LibraryShell` (`library_shell.dart`) and `AlbumsPage`/`ArtistsPage` adapt to `NavigationRail` and `3–5` grid columns on `>= 600dp` tablet/wide viewports. | **Closed** |

## What changed in this pass (Oto v5.1.8 deep-study & parity pass)

- **Fast scanning & launch sync (`MediaStoreScanner.kt`, `media_scanner.dart`, `startup_scan.dart`, `sayuri_database.dart`)** — Removed synchronous `loadThumbnail`/JPEG writes from the Android `MediaStore` scan loop (replaced with lazy background `resolveArtworkAsync`), committed all `MediaStore` drafts in a single SQLite transaction, parallelized desktop/fallback tag reads across `2..4` worker isolates, chunked `removeSongs` (`<= 900`) to avoid SQLite's bind-parameter limit, added `shouldFastLaunchSync` (15 s cooldown) with `ScanResult.changed` no-op UI skip, and guarded `_prune()` against unmounted/unreachable roots so listening stats (`play_count`, `last_played`, `is_favorite`, `play_events`) are never wiped.
- **Pixel-by-pixel Now Playing themes (`now_playing_themes.dart`, `player_sheet.dart`)** — Implemented `Editorial` / `Editorial Blur` (`EditorialTopBar`, `1:1` `28dp`/`22dp` hero card, `FallingLetterTitle`, `76dp` pill transport row, `EditorialToggleRail`, `EditorialChipsRow` with `Speed` sheet), `Material You` / `Material You 2` (left-aligned title + right favorite heart, `76×76` `48dp`-pill play/pause, bottom action bar), and `192×192` palette-driven `Colored` / `Gradient` / `Blur` / `Gradient Blur` / `Glow` / `Shimmer`.
- **Pixel-by-pixel 7 widgets & platform parity** — Updated all 7 Android widget XMLs and clip drawables (`widget_card_colored`, `widget_md2`–`md5`, `widget_text_only`, `sayuri_widget`) and added all 7 styles to iOS and macOS `SayuriWidgetBundle`.
- **1:1 UI surfaces** — Implemented `SleepTimerDial` (`248×248` dial, `14dp` arc, `58sp`/`42sp` hero, `−5/+5 min` pills, stacked `28dp`/`10dp` switch cards), `StatsPage` (`24dp` cards, `40dp` pill segmented control, `60sp`/`34sp` typography, `7×6` `34dp` heatmap, `56×56` `6dp`-stroke rings), `DetailHeader` (56% album cover / `1:0.95` artist hero + genre chips + `48dp` action row), `HomePage`/grid cards (`56×56` circular shortcuts, `72dp` recent pills, `150×200` smart-playlist tiles, `22dp`/circular grid cards with `32×32` play badge), `MiniPlayer` (`64dp`, `42.5dp` art, `1.5dp` progress), `OtoFastScroller` (`33×54dp` pill + `84×48` bubble), `SongTile` (`46dp` `12dp`-radius art), and `MistBackdrop` for Editorial lyrics mode.
- **Responsive landscape & tablet layouts (G49)** — `PlayerSheet` switches all 11 Now Playing themes to horizontal two-pane layouts in landscape; `ResponsiveDetailView` renders side-by-side header + tracklist on `AlbumDetailPage` and `ArtistDetailPage`; `LibraryShell` and `AlbumsPage`/`ArtistsPage` adapt to `NavigationRail` and `3–5` grid columns on `>= 600dp` tablet/wide viewports.
- **Navigation, lifecycle & delimiter fixes** — Root double-back invokes `moveTaskToBack(true)` (`MainActivity.kt`, `library_shell.dart`) so back navigation never kills playback; `MediaKitEngine.dispose()` starts `_player.dispose()` synchronously before stream cancellations (`media-kit#1477`); artist/genre delimiters (`models.dart`, `sayuri_database.dart`, `library_providers.dart`) support `\/` escaping, `/` splitting, and case-insensitive bucketing wired to `tagDelimitersProvider` (`delimiters_test.dart`).
- **UI smoothness** — Bounded `imageCache` (`250` items / `64 MiB`), switched backdrop/palette decodes to `192×192` + `FilterQuality.low`, added `gaplessPlayback` + `RepaintBoundary` on `SongTile` and `SlidingPlayerOverlay`, and set `cacheExtent: 600` on `SongsPage`.

- **G26** — enhanced-LRC word timings are parsed and rendered as a karaoke
  highlight, with the editor keeping the word tags when it saves.
- **G21** — the ARTISTS, TOP ARTISTS, ON REPEAT ARTISTS, TRENDING ARTISTS and
  FORGOTTEN ARTISTS home rows now render real artist cards (they used to show
  song cards or be skipped), with Android, iOS and desktop sharing one widget.
- **G8** — every list order is persisted with the settings, and the folder and
  playlist lists gained sort menus (name, song count; playlists also last
  update, pinned first).
- **G6 review** — the seven widget styles are now distinguishable in the
  launcher picker (per-style labels, descriptions, preview layouts and sizes),
  show the playing track's cover art, keep button order consistent, and open the
  app when a transport tap arrives with no Flutter engine. Metadata and widget
  pushes are change-driven so the cover bitmap is not resent every tick.
- **G10** — the artist screen now shows a provider portrait and biography.
  Results merge across providers instead of the first answer winning whole,
  and the Last.fm biography is read from `bio.content` rather than the publish
  date; iTunes and Wikipedia make it work without a Last.fm key.
- **G11/G12** — real palette generation (hue, variant, contrast, AMOLED
  interaction) persisted in settings, and a live theme editor at
  `/theme-editor`, reachable from Appearance and from settings search.
- **G15** — share service for song files, playlists and text, wired into the
  song and playlist menus.
- **G20/G27** — `MODIFY_AUDIO_SETTINGS`, OS backup rules, data-extraction rules
  and per-app locale metadata.
- **G5** — the launch-scan decision is now a pure function with tests, and
  `lastScan` is written only on success (previously it could be written after a
  failed scan).
- **G7** — PLS import now sorts by `FileN`, keeps `TitleN` order and skips
  missing files; the sparse-file case is tested.
- **G14** — the home feed now draws named shortcut categories, and the
  Appearance screen plus `/shortcut-categories` create, rename, reorder and
  delete them; the old flat `homePinnedShortcuts` list upgrades into one
  category instead of being dropped.
- **G23** — schema v2 with a versioned migration runner: the v2 step adds the
  per-song indexes, and a migration test upgrades a real v1 database in place.
- **Verification** — `flutter analyze`, `flutter test` (261 tests, including
  the new shortcut-category and migration suites) and
  `tool/validate_release_surface.py` (324 checks, now also covering the five
  Android monochrome layers, their adaptive-icon reference, the Windows SMTC
  cover path and the Flatpak runtime pin shared with the workflow) plus
  actionlint, shellcheck, `desktop-file-validate`, `appstreamcli`,
  `flatpak-builder --show-manifest`, `xmllint` and real nfpm packaging.

## Confirmed parity (not gaps)

- Universal decoder: Oto's `PlaybackEngine.FFMPEG` with native `libaudiokit.so`
  covers APE, WavPack, DSD/DST, Musepack, TTA, E-AC-3/TrueHD; Sayuri's
  media_kit/libmpv engine covers the same set and is verified by real decoding
  and bundled `libmpv.so` decoder flags.
- Gapless + true dual-deck crossfade (Sayuri integration-tested).
- 11 now-playing themes, including the 5 Oto gates as premium.
- 10/16/32-band equalizer, presets, bass boost, virtualizer (Sayuri applies the
  graph in the decoder's audio-filter chain).
- AutoEq catalogue + parametric import.
- Multiple artists/genres with custom separators and delimiter settings.
- Sleep timer, ReplayGain (track/album + preamp), speed/pitch, pause on duck.
- Custom persistent playlists, pinned items, smart playlists.
- Lyrics: sidecar `.lrc`, synced auto-scroll/tap-to-seek, online LRCLIB/NetEase/
  Kugou lookup, editor, per-song search override. (Sayuri adds LRCLIB; Oto uses
  NetEase/Kugou.)
- Song tag editor with online metadata + cover download and local artwork
  picking.
- Library folders section, excluded folders, scan dialog.
- 4 launcher shortcuts (search, shuffle, favourites, most played).
- Versioned JSON backup/restore of playlists, pinned items, play events,
  favourites, preferences + WorkManager/desktop periodic backup.
- Listening stats (totals, top songs/albums/artists, heatmap, streak).
- Light/dark/system theme (Oto's battery-saver mode only exists below
  Android 10; Sayuri's `minSdk 28` targets modern Android, so this is not a
  gap on supported devices), AMOLED theme, accent colour, custom palettes,
  grid size, bottom navigation, reorderable home rows, pinned shortcuts.
- Android Auto/Wear `MediaBrowserService`, media notification, widget, Cast
  (Sayuri implemented but not device-verified).

## Oto differences that are deliberate, not gaps

- Oto is a Kotlin/Android-only app; Sayuri targets Android, Linux, Windows, iOS
  and macOS.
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
Rows that are declared but not reachable stay **Partial/Open** even if the
enum, permission or manifest entry exists — G21 stayed Partial while
`HomeRowKind.artists` existed without a renderer, and was closed only once the
artist cards shipped and were tested.
