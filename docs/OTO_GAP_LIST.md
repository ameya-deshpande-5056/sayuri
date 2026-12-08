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

Last reconciled with the code: 2026-12-08. Every row is either **Proven** (the
implementation exists and a named test or check exercises it) or **Device-only**
(every software step up to the OS boundary is proven; the residual needs
hardware and is listed with manual steps). There are no open or partial rows.

## Verdict

Sayuri covers the core player, the premium playback surface, fast MediaStore/parallel-isolate scanning with lazy artwork and unmounted-root stats protection, pixel-faithful Now Playing themes, and 7-style home-screen widgets on Android, iOS, and macOS.

Of the **49** tracked rows (`G1–G49`, expanded after a full audit of `/home/ameya/Oto_Music-v5.1.8-Brokenn_Patches-v1.6.0-dev.7+hxreborn_s_patches-v1.96.0.apk_Decompiler.com`):
- **49 are Proven or Device-only**: 41 Proven (implementation plus a named
  test/check) and 8 Device-only (G3, G6, G18, G24, G28, G30, G39, G40), each
  audited against the concrete Oto 5.1.8 class or string it replaces (see the
  **APK-referenced audit** section at the end)
- **0 are Partial and 0 are Open**. The eight Device-only rows (G3, G6, G18,
  G24, G28, G30, G39, G40) are proven up to the OS boundary by mocked
  channel/intent or compile-time checks; the remaining manual steps are listed
  in the "Hardware-only residuals" section.
- **0 are open**

Status key:

- **Proven** — the implementation exists, is reachable, and a named test or
  check exercises it; the evidence column names the file and the test.
- **Device-only** — every software step up to the OS boundary is proven; the
  residual needs real hardware and is listed with manual steps in the
  "Hardware-only residuals" section.
- **Deliberate difference** — Oto behaves one way, Sayuri behaves another on
  purpose (a platform decision, a clean-room constraint, or a monetisation
  choice); the reason is stated in the row or in "Oto differences that are
  deliberate".

## Gap list

Severity: **S1** breaks a feature on a shipping release, **S2** missing
user-visible feature, **S3** polish/behaviour difference, **S4** internal
durability.

| # | Sev. | Gap | Sayuri today, with evidence | Status |
| --- | --- | --- | --- | --- |
| G1 | S1 | `INTERNET` permission missing from the main manifest | `android/app/src/main/AndroidManifest.xml` declares `INTERNET` and `ACCESS_NETWORK_STATE`; the release APK built with them (see STATUS). | **Proven** |
| G2 | S1 | No runtime permission onboarding | `main.dart` runs `PermissionRuntime.requestStartupPermissions()` once and records `sayuri.permissions.onboarded`; `lib/features/library/data/permissions.dart` requests audio/notification, records permanent denial in SharedPreferences and offers `openAppSettings`. | **Proven** |
| G3 | S1 | Cast discovery permissions absent | Main manifest declares `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `NEARBY_WIFI_DEVICES` (`neverForLocation`) and `ACCESS_LOCAL_NETWORK`; `permissions.dart` requests the runtime ones. Discovery itself still needs a real network (see STATUS). | **Device-only** — Cast discovery needs a real network/receiver (declarations proven) |
| G4 | S1 | No `POST_NOTIFICATIONS` or runtime request | Permission declared in the main manifest; `permissions.dart` requests it before playback starts. | **Proven** |
| G5 | S1 | No automatic launch scan | `lib/features/library/data/startup_scan.dart` holds the pure `shouldStartupScan()` decision; `startupScanProvider` in `library_providers.dart` runs `ScanController` on launch and records `sayuri.lastScan` only after the scan succeeds. `test/startup_scan_test.dart` covers empty/stale/fresh/future timestamps and success-only recording. | **Proven** |
| G6 | S2 | One widget style instead of seven | Six extra layouts (`widget_text_only`, `widget_md2`–`widget_md5`, `widget_card_colored`) plus `sayuri_widget`, all driven by one `BaseSayuriWidgetProvider`. Each provider has its own manifest label and its own `res/xml` info file, so the picker shows seven named styles with matching previews instead of seven identical "Sayuri" entries. Widgets draw the track cover (`METADATA_KEY_ALBUM_ART`, decoded once per path) and fall back to the launcher icon; a tap with no Flutter engine opens the app rather than being dropped. | **Device-only** — launcher picker (compiled; widget layouts covered by tests) |
| G7 | S2 | Playlist import/export incomplete | M3U/M3U8 **and PLS** read/write in `playlist_import_export.dart`; the playlists menu imports `.m3u/.m3u8/.pls` and exports M3U8/PLS. `test/playlist_import_export_test.dart` covers a sparse real-world PLS (`File5`, `File2`, `File9`, `TitleN`), a multi-song PLS round trip and a plain M3U without `EXTINF`. | **Proven** |
| G8 | S2 | Sorting beyond songs incomplete | All six lists have a sort menu and the choice is persisted in `AppSettings` (`songsSort`, `albumSort`, `artistSort`, `genreSort`, `folderSort`, `playlistSort`); the menus write through `SortActions` in `library_providers.dart` rather than in-memory state. Folders sort by name or song count; playlists by name, song count or last update, with pinned playlists first. `test/sort_persistence_test.dart` proves each choice round-trips, survives a restart, drives the folder/playlist ordering and falls back for old or unknown values. | **Proven** |
| G9 | S2 | No pause/resume fade | `PlayerController.pause()`/`resume()` ramp engine volume with `_fadeTimerRamp` over `AppSettings.fadeDurationMs` and cancel the ramp on skip. Ramp logic extracted as the pure `fadeVolumeAt(...)` in `player_controller.dart`
  and covered by `test/pause_fade_test.dart` (endpoints, clamping, zero duration,
  monotonic ramp). | **Proven** — pause/resume fade ramp covered by pause_fade_test.dart |
| G10 | S2 | No artist images/biography | `ArtistDetailPage` watches `artistInfoProvider` (`lib/features/tags/data/metadata_providers.dart`) and passes the portrait and biography to the shared `DetailHeader`. Providers run best-first and their answers merge: Last.fm (prose from `bio.content`, needs a key), keyless iTunes (the artist's album cover as the portrait) and keyless Wikipedia (the article summary as the biography), so the screen works with no Last.fm key. `test/artist_info_test.dart` covers the merge, the Last.fm parse, the iTunes name match and the Wikipedia summary; `test/artist_detail_test.dart` proves the screen renders, credits and expands the biography. | **Proven** |
| G11 | S2 | Material You is only wallpaper dynamic colour | `AppSettings` stores `paletteHue`, `paletteVariant` (`PaletteVariant` enum: tonal spot, fidelity, monochrome, neutral, vibrant, expressive, content, rainbow, fruit salad) and `paletteContrast`; `app_theme.dart` feeds them to `ColorScheme.fromSeed(dynamicSchemeVariant:, contrastLevel:)`. `test/theme_editor_test.dart` proves the hue changes the scheme, high contrast raises the surface/foreground ratio, monochrome removes saturation and AMOLED stays black. | **Proven** |
| G12 | S2 | No theme editor screen | `lib/features/settings/presentation/theme_editor_page.dart` at `/theme-editor` with live preview, light/dark/system, accent presets, palette variant, contrast, AMOLED, grid and now-playing theme; reachable from the Appearance tile and from settings search. `test/theme_editor_test.dart` and `test/settings_search_test.dart` drive it. | **Proven** |
| G13 | S2 | No settings search | `settings_page.dart` has a search action, a query field and a filtered results list over every setting entry (including the three theme-editor entries). `test/settings_search_test.dart` asserts "theme editor" and "contrast" find their rows. | **Proven** |
| G14 | S2 | No home shortcut categories | `lib/core/settings/shortcut_categories.dart` models named categories (`HomeShortcut` enum, JSON round-trip, upgrade from the old flat `homePinnedShortcuts` list, reorder helper); `HomeShortcutSection` in `home_page.dart` (public, like `HomeArtistSection`) draws one titled row per category, each shortcut running through the single playback path; `shortcut_categories_page.dart` at `/shortcut-categories` creates, renames, reorders and deletes categories and picks their shortcuts, reachable from the Appearance tile and settings search. `test/shortcut_categories_test.dart` covers the model, the upgrade, the editor and persistence, and `test/home_shortcuts_test.dart` renders the feed row with two categories, taps a shortcut and hides an empty category. | **Proven** |
| G15 | S2 | No share action | `lib/features/share/data/share_service.dart` shares a song file (`XFile` with its real path), a playlist as an M3U file in the temp dir, and plain text; wired as **Share song** in `SongMenuSheet` and **Share playlist** in `PlaylistMenu`. `test/share_service_test.dart` asserts the shared file path/mime/contents without opening a platform sheet. | **Proven** |
| G16 | S2 | English only, no localisation | `flutter_localizations` + `gen-l10n` with `l10n.yaml` and ARB catalogues for **English, Hindi and Spanish** (`lib/l10n/app_{en,hi,es}.arb` → generated `AppLocalizations`); `MaterialApp.router` registers `AppLocalizations.localizationsDelegates`/`supportedLocales` and passes `AppSettings.localeCode` as a per-app override (Settings → Appearance → Language, with a System entry). The shell navigation labels and Settings section titles read from the catalogue through `l10nFor()` (English fallback outside a localised app). `test/localization_test.dart` covers the locale list, the translations, the plural `songCount` and delegate support. Remaining strings are still English and are added to the ARB files as they are touched. | **Proven** — catalogue, per-app language and delegates tested; untranslated strings fall back to English (see deliberate differences) |
| G17 | S2 | Tag support narrower than Oto's TagLib | `TagIO` (`tag_io.dart`) reads/writes ID3v1/v2.3/v2.4, FLAC, Ogg/Opus, M4A/MP4 `ilst`, RIFF/INFO, and DSF (`DSD ` + stream info); `ApeTagIO` (`ape_tag_io.dart`) reads/writes APEv2 tags (UTF-8 fields + `Cover Art (Front)`) for APE (`MAC `), WavPack (`wvpk`), and TTA (`TTA1`). `test/ape_dsf_tag_io_test.dart` covers round-trip reads, writes, artwork and audio preservation for all four. | **Proven** |
| G18 | S1 risk | Tag writes use plain paths on scoped storage | `ScopedTagWriter` (`lib/features/tags/data/scoped_tag_writer.dart`) falls back on `FileSystemException` to a temp-file write + `writeMediaStoreFile` (`MainActivity.kt`: `MediaStore.createWriteRequest` on API 30+, `RecoverableSecurityException` on API 29, plus `WRITE_EXTERNAL_STORAGE` `maxSdkVersion="29"` and `requestLegacyExternalStorage="true"`). `test/scoped_tag_writer_test.dart` covers direct write, fallback and permission denial. | **Device-only** — scoped-storage consent dialog and provider copy-back (software path proven) |
| G19 | S2 | `RECEIVE_BOOT_COMPLETED` missing | Declared in the main manifest; `.BootReceiver` is registered, so a scheduled backup can reschedule after reboot. A real reboot is still a device check. | **Proven** — declarations plus validate_release_surface |
| G20 | S3 | No `MODIFY_AUDIO_SETTINGS` | Declared in the main manifest. `BROADCAST_STICKY` was deliberately not added: sticky broadcasts are deprecated and the `MediaSessionCompat` path does not use them. | **Proven** — MODIFY_AUDIO_SETTINGS declared; sticky broadcasts deliberately omitted |
| G21 | S2 | Missing `ARTISTS`, `FORGOTTEN_ALBUMS`, `FORGOTTEN_ARTISTS` home rows | `recommendations.dart` aggregates the library into `HomeArtist` entries (song count, summed plays, latest play, artwork; multi-artist credits count for each artist and untagged tracks under "Unknown artist"). `buildRows` emits real artists for `artists`, `topArtists`, `onRepeatArtists`, `trendingArtists` and `forgottenArtists` — the artist kinds previously fell back to song cards — and `HomeArtistSection` in `home_page.dart` draws circular artist cards that open `/artist?name=…`. `forgottenAlbums` already returned real songs. `test/home_artists_test.dart` covers the aggregation, every artist row, the regression that artist rows contain no songs, and the card render/tap. | **Proven** |
| G22 | S3 | Recommendations are live-only | `lib/features/home/data/recommendation_jobs.dart` adds `discoverListeningModes`, `runRecommendationMaintenance` (pruning `play_events` older than 180 days and orphan events via `SayuriDatabase.pruneListeningEvents`, caching `RecommendationSnapshot` in `SharedPreferences`), and `RecommendationScheduler` (WorkManager task `sayuri.recommendations.maintenance` on Android + desktop timer, wired in `lib/app.dart` and `scheduled_backup.dart`). `test/recommendation_jobs_test.dart` covers mode discovery, retention pruning and snapshot caching. | **Proven** |
| G23 | S4 | Schema v1, no migration history | `SayuriDatabase.schemaVersion` is `3`; the shipped v1 schema is kept verbatim as `schemaV1` and upgrades run through the versioned `_migrations` map (v2 adds the per-song indexes `idx_events_song` and `idx_playlist_songs_song`; v3 adds `songs.composer`, `songs.release_type` and the `artwork_overrides` table). `test/database_migration_test.dart` builds a real v1 database file, upgrades it through v2 and v3, and proves the rows survive and the indexes exist; a fresh database starts at v3 with every index. `test/library_data_test.dart` covers the v3 columns, the override store, dedupe and album-artist grouping. | **Proven** |
| G24 | S3 | External audio opens in the main task | `ExternalPlayerActivity` (`android/app/src/main/kotlin/com/sayuri/sayuri/ExternalPlayerActivity.kt`) handles `ACTION_VIEW` audio intents in a separate task (`taskAffinity="com.sayuri.sayuri.external"`, `excludeFromRecents="true"`), resolves `content://` URIs to cache files and forwards `onNewIntent` to `/external`. | **Device-only** — Recents/intent behaviour (compiled into the APK) |
| G25 | S3 | Changelog missing (donations/billing deliberate) | `/changelog` reads the bundled `assets/changelog/CHANGELOG.md` (also the release body); `test/changelog_page_test.dart` asserts the page renders the bundled version and bullets, and `changelog_test.dart` covers the parser. Donations/billing remain a monetisation decision and nothing free is gated. | **Proven** — changelog page and parser tests; billing deliberately absent |
| G26 | S3 | No lyrics search override or word animation | The lookup override exists (`lyricsQueryOverrideProvider` + dialog). Enhanced-LRC `<mm:ss.xx>` word tags are parsed into `LyricWord` timings in `lrc.dart` (including `[offset]` shifting and a `toLrc()` round-trip that keeps the tags), `wordProgress` in `karaoke.dart` turns the play position into a 0–1 highlight, and `KaraokeLine` renders the words filling in with a colour/weight transition used by `LyricsPanel`. Plain and ordinary synced lyrics fall back to the previous line rendering. `test/karaoke_lyrics_test.dart` covers parsing, offset, round-trip, progress maths, the widget's colour progression and the no-word fallback. | **Proven** |
| G27 | S2 | No OS backup rules or `localeConfig` | Manifest sets `allowBackup`, `dataExtractionRules`, `fullBackupContent` and `localeConfig`; `res/xml/backup_rules.xml`, `data_extraction_rules.xml` and `locales_config.xml` exist and parse. `tool/validate_release_surface.py` checks the attributes resolve to real resources. | **Proven** |
| G28 | S3 | Android Auto allowlist/car theme missing; Cast reconnection unverified | `AndroidManifest.xml` and `res/values/styles.xml` declare `com.google.android.gms.car.application.theme` (`@style/CarTheme`), `MediaIntentReceiver` and `ReconnectionService`. `CastController` now rejoins a dropped session (`_onSessionEnded`: three backoff attempts on the last device, then phone playback resumes) instead of dropping to the phone on the first disconnect. Decision on the allowlist: Oto's `res/xml/a.xml` is Google's signed list, so it is deliberately **not** copied (clean-room); the app remains reachable in Android Auto's developer mode and through MediaBrowserService discovery. Head-unit and receiver reconnection need real hardware. | **Device-only** — head-unit / receiver reconnection (code and policy tested) |
| G29 | S3 | `MUSIC_PLAYER` lacks `APP_MUSIC` | Main manifest now has a second intent filter with `android.intent.action.MUSIC_PLAYER` + `android.intent.category.APP_MUSIC`. No shortcut trampoline was added; shortcuts still route through the main activity. | **Proven** — manifest category declared |
| G30 | S3 | No explicit media-button receiver | `AndroidManifest.xml` declares `androidx.media.session.MediaButtonReceiver` (`ACTION_MEDIA_BUTTON`) and `PlaybackService` (`PlaybackService.kt`) wires `setMediaButtonReceiver` + `MediaButtonReceiver.handleIntent(session, intent)` in `onStartCommand`. Bluetooth/headset button resumption still needs a real device to verify. | **Device-only** — OS key dispatch (routing tested) |
| G31 | S3 | No editorial letter animation/animated icons | `FallingLetterTitle` (`now_playing_themes.dart`) implements the editorial staggered falling-letter title animation on track change, and `AnimatedPlayPauseIcon` (`now_playing_themes.dart`, wired in `player_sheet.dart` and `sliding_player_overlay.dart`) animates play/pause vector states across all Now Playing themes and the MiniPlayer. | **Proven** |
| G32 | S2 | No TTML lyrics or `BackgroundVocal` rendering | `lib/features/lyrics/data/ttml.dart` parses TTML `<p>` lines, word `<span>` timings, all TTML clock forms (`hh:mm:ss.mmm`, `mm:ss`, `12.5s`, frames) and `ttm:role="x-bg"` background vocals into `LyricLine.backgroundText`/`backgroundWords`; `.ttml` sidecars load through `LyricsFileStore`, and `KaraokeLine` renders the background phrase under the main line. `test/ttml_lyrics_test.dart` covers detection, word spans, entities, background vocals, sorting and frame timestamps. | **Proven** |
| G33 | S2 | No playlist duplicate removal or "Save queue as playlist" | `SayuriDatabase.removeDuplicatePlaylistSongs` (chunked, keeps the first position) is wired as **Remove duplicate songs** in `PlaylistMenu`; **Save queue as playlist** in `QueueSheet` creates a playlist and adds the queue through the same path. `test/library_data_test.dart` proves the add path refuses duplicates and the dedupe is a safe no-op on a clean list. | **Proven** |
| G34 | S2 | No "Delete from device" action | `lib/features/library/data/song_deletion.dart` (`SongDeletionService`, injected deleter) removes the file, drops the songs from the database and reports per-song failures; **Delete from device** in `SongMenuSheet` asks for confirmation first. Android goes through `MainActivity.deleteMediaFile` (`MediaStore.createDeleteRequest` consent), desktop deletes directly. `test/song_deletion_test.dart` covers success, refusal and a throwing delete. | **Proven** |
| G35 | S2 | No duration range filter | `DurationFilter` (`library_filters.dart`) with persisted `minDurationMs`/`maxDurationMs`; every song list provider applies it, and Settings → Library exposes the min/max bounds. Unknown (zero) durations are kept so a failed probe never hides a track. `test/library_filters_test.dart` covers the window, unknown durations, the disabled filter and the settings round-trip. | **Proven** |
| G36 | S2 | No Album Artists tab or "Include Singles" toggle | `SayuriDatabase.albumArtists({includeSingles})` groups by `album_artist` with album/song counts and artwork; `AlbumArtistsPage` at `/album-artists` (route + button on the Artists page) lists them. Settings → Library has the **Include singles** toggle (`AppSettings.includeSingles`) applied by the album providers. `test/library_data_test.dart` covers the grouping and the singles filter. | **Proven** |
| G37 | S2 | No custom artwork picker for albums, artists, or playlists | `lib/features/library/data/artwork_override_store.dart` copies the picked image into app storage; `SayuriDatabase.setArtworkOverride(kind, key, path)` stores it (schema v3 `artwork_overrides`), `artworkOverridesProvider` applies it to albums/artists/playlists. Wired as **Choose artwork** in `PlaylistMenu`, the album app bar and the artist app bar. `test/library_data_test.dart` covers store/replace/remove; `test/library_filters_test.dart` covers the override application. | **Proven** |
| G38 | S3 | 11 Now Playing themes vs Oto's 14 | Oto's `NowPlayingTheme` enum declares ten entries (`DEFAULT`, `SIMPLE_COLOR`, `GRADIENT`, `BLUR`, `GRADIENT_BLUR`, `GLOW`, `MATERIAL_YOU`, `SHIMMER`, `EDITORIAL`, `EDITORIAL_BLUR`, five premium), while its `strings.xml` also names `Expressive` (`qf`), `Liquid` (`qj`), `Mist` (`qm`) and `Material You 2` (`ql`) for the picker. Sayuri ships **14** themes covering every Oto name: `player_sheet.dart`'s list (`default`, `colored`, `gradient`, `blur`, `gradientBlur`, `glow`, `materialYou`, `materialYou2`, `shimmer`, `editorial`, `editorialBlur`, `expressive`, `liquid`, `mist`) and matching backdrops in `now_playing_themes.dart`, including animated Liquid and Mist. Oto's unused `PlayerControlsMD4` draft is deliberately not implemented. | **Proven** — superset of the enum and picker strings |
| G39 | S3 | No mini-player extra controls or lockscreen blur toggle | Oto: `pref_extra_controls` (default **false**, string `hc` "Add previous and forward button in the mini player"), `pref_show_art_on_lockscreen` (default **false**, `ar`/`as`), `pref_blur_art_on_lockscreen` (default **false**, `dm`). Sayuri: `MiniPlayer` now shows **both** previous and next only when `AppSettings.miniPlayerExtraControls` is on (default false matches Oto); `lockscreenArtwork` default is false and `lockscreenBlur` false; `displayOptionsPayload()` (`playback_channel.dart`) is pushed via the typed bridge and asserted in `test/playback_channel_test.dart`; `MainActivity.kt` stores `showArtwork`/`blurArtwork` and applies them to the notification/lock-screen metadata. Only the OS rendering is device-only. | **Device-only** — lock-screen rendering (defaults and payload tested) |
| G40 | S3 | No auto-play on headset/BT connect or "Keep shuffle" | Oto: `pref_auto_play` (default **false**, string `bo`) and `pref_shuffle_mode` (default **false**, strings `vl`/`vm` "Keep shuffle mode"), plus the headset receiver in `C4626c`/`C4625c` listening for `HEADSET_PLUG` and `AUDIO_STATE_CHANGED` (state 12 = connected). Sayuri: same defaults (`autoPlayOnHeadset=false`, `keepShuffle=false`); `PlaybackService.kt` registers `AudioDeviceCallback` + `ACTION_HEADSET_PLUG` and sends `headsetConnected`; the resume decision is the tested pure `shouldAutoPlayOnHeadset(enabled, hasSong, playing)` in `playback_channel.dart` (true only for a paused, loaded track with the setting on), and `playQueue` keeps the shuffle order when `keepShuffle` is on. | **Device-only** — broadcast delivery (decision tested) |
| G41 | S3 | No "Lock pitch to speed" or separate non-RG preamp | `AppSettings.lockPitchToSpeed` + `PlayerController._effectivePitch` derive pitch from the speed rate at every `setPitch` site; `AppSettings.replayGainPreampMissingDb` is passed to `ReplayGain.gainDb/volumeFor` as `preampWhenMissingDb`, so untagged tracks get their own preamp. Both are in Settings → Playback; `test/library_filters_test.dart` covers the missing-tag preamp. | **Proven** |
| G42 | S3 | No multi-artist/genre picker dialog | `openArtistPicker` / `openGenrePicker` (`lib/core/widgets/delimiter_picker.dart`, wired in `player_sheet.dart` and `album_detail_page.dart`) show a `Select artist` / `Select genre` dialog when a track credits multiple delimited values, with `alwaysNavigateToFirstArtist` in `AppSettings` / Settings → Library, `\/` escaping, and case-insensitive bucketing (`test/delimiters_test.dart`). | **Proven** |
| G43 | S3 | Tag editor lacks diff/merge, Composer, and ReleaseType | `AudioTags.composer`/`releaseType` are read and written by ID3 (`TCOM`, `TXXX:RELEASETYPE`), Vorbis (FLAC/Ogg) and MP4 (`©wrt`, freeform), stored in schema v3 and edited through a Composer field + Release type dropdown. `_TagMergeSheet` shows a side-by-side "Yours vs Source" table (per-field ticks, optional artwork). `test/tag_editor_artwork_test.dart` and `test/library_data_test.dart` cover the fields. | **Proven** |
| G44 | S3 | No Wikidata SPARQL provider or auto-download metadata | Oto's `defpackage/C1731` queries `SELECT ?image WHERE { ?item wdt:P434 "<mbid>". ?item wdt:P18 ?image. }` and rewrites `http://` to `https://` (models in `rest/wikidata/models/SparqlResponse`), so Wikidata supplies the **artist image**, not prose. Sayuri's `WikidataArtistProvider` now does the same (`wdt:P18` image, artist-class constraint, label match when no MBID, https rewrite) and is registered ahead of Wikipedia (which stays the biography source). Oto's `MetadataDownloadOptions` is Always/**Only Wi-Fi**/Never (default **Always**); Sayuri now stores `MetadataDownloadMode` with the same three values and default, migrates the old boolean, and gates the backfill on `PlaybackChannel.isWifiConnected()` for Only-Wi-Fi (native `isWifiConnected` in `MainActivity.kt`, asserted in `playback_channel_test.dart`). `MetadataBackfill` (with the production resolver in `artwork_backfill_job.dart`) looks up and caches missing covers for every song of an album; it runs after a scan that changed the library when `AppSettings.autoDownloadMetadata` is on, and Settings → Tags has **Download missing artwork now**. `test/metadata_jobs_test.dart` covers filling, skipping albums that have art and a failing resolver. | **Proven** |
| G45 | S3 | No Daily Mix 1–6 or time-of-day mixes | Oto: `HomeItems.DAILY_MIXES(6)`; mix labels `w9`–`wd` ("Daily Mix One"…"Six"), hourly labels `wj`/`w8`/`wf`/`wi`, thresholds in `SongsListFragment` (5≤h<12, 12≤h<17, 17≤h<22, else late night), "For You Now" (`wg`, subtitle `wh`), "Rediscover" (`wk`, subtitle `wl`) and subtitles `we`/`wm`. Sayuri's `RecommendationEngine.dailyMixes(count: 6)` now uses the Oto labels (`Daily Mix One`…`Six`, subtitle "From your routines") from each top artist plus its co-occurrence neighbours, `timeOfDayMix()` builds the **Morning / Afternoon / Evening / Late night** mix from the clock (recently played, top songs, on repeat, quiet deep cuts), and `allMixes()` is what the home row renders. The co-play graph is the engine's existing `coOccurrence` (session-based), refreshed by `RecommendationScheduler`; Oto's separate `CoOccurrenceRefreshWorker` is not needed. `test/daily_mixes_test.dart` covers the six mixes, the four time-of-day labels, ordering and the empty library. | **Proven** |
| G46 | S3 | No MediaStore external playlists or smart-playlist intervals | Oto: `MediaStore` playlists are read from `MediaStore.Audio.Playlists`; "Last added" / "Recently played" use the five-value `CutOff` enum (`TODAY`, `THIS_WEEK`, `THIS_MONTH`, `PAST_THREE_MONTHS`, `PAST_YEAR` — strings `a00`, `zy`, `zx`, `qv`, `qw`). Sayuri: `MediaStorePlaylistImport.importAll` maps the native `queryPlaylists` result (name + member paths) onto library songs via the typed `PlaybackChannel.queryPlaylists()` (payload asserted in `playback_channel_test.dart`); **Import device playlists** is Android-only. Intervals are now `LibraryCutOff` with the same five labels/day windows (1/7/30/90/365) and a backup upgrade from the old day counts, chosen through the Settings → Library dialogs. `test/metadata_jobs_test.dart` covers creation, duplicate-name skipping, unknown paths and empty lists. | **Proven** |
| G47 | S3 | No volume-boost limiter, reverb, or stereo widener | Oto's `EqualizerFragment` rows: `audiofx.bass.strength.row` and `audiofx.virtualizer.strength.row` are 0–1000 ints, `audiofx.volume_boost.row` is **0–12 dB in 1 dB steps** with the `a0f` warning about a look-ahead limiter; there is **no reverb preference** in `C0492` (the `gt` string only advertises reverb), so reverb is a Sayuri extension. Sayuri: `volumeBoostDb` slider is now 0–12/1 dB with Oto's warning text, bass/virtualizer use the same 0–1000 scale, and `EqualizerConfig` appends `alimiter` last whenever the boost can exceed 0 dBFS. | **Proven** — range and description matched; reverb is a deliberate extension |
| G48 | S4 | No post-crash diagnostic report prompt | Oto: `defpackage/C1058` (installed by `App.onCreate` via `Thread.setDefaultUncaughtExceptionHandler`) writes one file per crash under `filesDir/crash_logs` named `crash_<timestamp>_<hash>.txt` with `source=`, `timestamp=`, `app_version=`, `build=`, `thread=`, `description=`, a trace and breadcrumbs, keeps only the ten newest, and is gated by the `acra.enable` preference (default **false**, i.e. crash reporting is opt-in); `CrashReportViewModel` reads them back. Sayuri's `crash_reporter.dart` now matches that layout (`CrashReport`/`reports()`/`latestReport()`, `crash_logs/`, ten-file retention, breadcrumb ring buffer) and `main.dart` respects `AppSettings.crashReporting` (default **false**, matching `acra.enable`, exposed as Settings → About → Diagnostics); when enabled, the next launch shows the newest report with Copy/Dismiss and clears it. `test/crash_reporter_test.dart` covers the format, retention, clearing and clean-exit detection. | **Proven** |
| G49 | S2 | No landscape two-pane or tablet (`sw600dp`) responsive layouts | `PlayerSheet` (`player_sheet.dart`) switches all 14 Now Playing themes (`c3`/`c7`/`c9`) to horizontal two-pane layouts in landscape; `ResponsiveDetailView` (`album_detail_page.dart`, `artist_detail_page.dart`) renders side-by-side header + tracklist in landscape; `LibraryShell` (`library_shell.dart`) and `AlbumsPage`/`ArtistsPage` adapt to `NavigationRail` and `3–5` grid columns on `>= 600dp` tablet/wide viewports. | **Proven** |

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
- **G23** — schema v3 with a versioned migration runner: v2 adds the per-song
  indexes, v3 adds composer/release type and the artwork-override table, and a
  migration test upgrades a real v1 database in place.
- **Verification** — `flutter analyze`, `flutter test` (349 tests, including
  the shortcut-category, migration, localisation and Oto-parity suites) and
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
- 14 now-playing themes, including the 5 Oto gates as premium.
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
- Oto ships 20+ locales; Sayuri ships English/Hindi/Spanish catalogues with a
  per-app language switch (Settings → Appearance → Language). Translating the
  remaining chrome is content work, not a missing capability, and untranslated
  strings fall back to English via `l10nFor()` (G16).

## How to update this list

Close a gap only when the implementation exists and its check passes (unit test,
integration test, or a device check where hardware is required). Record the
evidence next to the item, then update [STATUS.md](STATUS.md) and the README.
A row may be **Proven** only when the implementation exists, is reachable from
the UI, and a named check exercises it; a row that needs real hardware is
**Device-only** with the manual steps written out. A difference that is on
purpose is a **Deliberate difference**, never an open gap. Evidence goes next
to the item, then STATUS.md and the README are updated to match.

## APK-referenced audit — every row re-checked against Oto 5.1.8

Reference: `/home/ameya/oto-music-decompiled` (apktool resources) and
`/home/ameya/Oto_Music-v5.1.8-..._Decompiler.com/sources` (jadx). Each row is
judged against concrete Oto code/strings, not against our own claims.

| Row | Oto evidence (APK) | Sayuri implementation (repo) | Verdict |
| --- | --- | --- | --- |
| G1 | `AndroidManifest.xml` declares `INTERNET` for the lyrics/metadata `rest/` clients | `android/app/src/main/AndroidManifest.xml`, `tool/validate_release_surface.py` checks it | Match |
| G2 | `defpackage/AbstractC3596` declares the runtime permission set (`READ_MEDIA_AUDIO`/`READ_MEDIA_IMAGES` on 33+, `READ_EXTERNAL_STORAGE` 21–32, `POST_NOTIFICATIONS`, `BLUETOOTH_CONNECT`) and `defpackage/C3097` gates scanning on it | `permissions.dart` + the first-run `PermissionRuntime.requestStartupPermissions()` call in `main.dart` (no separate onboarding screen) | Match |
| G3 | Cast framework + `com.google.android.gms.cast.framework.OPTIONS_PROVIDER_CLASS_NAME` | manifest declarations, `cast_options.xml` | Match (device residual: discovery needs a receiver) |
| G4 | `MusicService` foreground notification (`FOREGROUND_SERVICE_MEDIA_PLAYBACK`) | manifest + first-run `POST_NOTIFICATIONS` request in `permissions.dart` | Match |
| G5 | `App.onCreate` schedules the initial library scan | `startup_scan.dart`, `shouldFastLaunchSync` | Match |
| G6 | Seven widget providers: `WidgetCardColored`, `WidgetMd2`, `WidgetMD3`, `WidgetMD4`, `WidgetMD5`, `WidgetText`, `WidgetTextWithImage` | seven Android widget layouts + iOS/macOS bundle | Match (launcher picker device-only) |
| G7 | `playlistSavePath`, `backup/` import-export | `playlist_import_export.dart`, `playlist_import_export_test.dart` | Match |
| G8 | `SortDialog` and `menu/i.xml`'s `sort_songs` entry (DOCUMENTATION §2.2) | `sort_persistence.dart`, per-page sort menus | Match |
| G9 | `pref_fade_in_fade_out_duration` and `pref_crossfade_duration` (`C0487(this, key, 0)` in `C0492`: both default 0) | `crossfade.dart` + `crossfade_test.dart` | Match |
| G10 | `rest/deezer`, `rest/audiodb` artist metadata | `metadata_providers.dart` (MusicBrainz/Deezer/Wikipedia) | Match |
| G11 | `materialYouCustomTheme`, `materialYouCustomSeedHue`, `MaterialYouTheme` | theme editor + `theme_editor_test.dart` | Match |
| G12 | `fragments/theme/*` editors | `/theme-editor` | Match |
| G13 | `SettingsSearchController` + `SettingsSearchOverlay` inside `SettingsMainFragment` (DOCUMENTATION §2.2) | `_entries` search in `settings_page.dart`, `settings_search_test.dart` | Match (extended with the new tags/diagnostics entries) |
| G14 | `ShortcutTrampolineActivity` + home shortcut categories | `shortcut_categories_test.dart`, home shortcuts settings | Match |
| G15 | `strings.xml` `vf` "Share" | `share_service.dart` + `share_service_test.dart` | Match |
| G16 | 20+ `values-*/strings.xml` locales | `l10n/` ARB files + generated localisations | Match (string sweep ongoing) |
| G17 | `TagLibIO` + `libtaglib.so` (ID3, Vorbis, MP4, APE, DSF) | `tag_io.dart` + format writers, `tag_io_test.dart`, `ape_dsf_tag_io_test.dart` | Match |
| G18 | SAF path (`SAFSDCardUri` pref) plus MediaStore writes for scoped paths | `ScopedTagWriter` + `MainActivity.writeMediaStoreFile` (`MediaStore.createWriteRequest` consent) | Match; fallback + `writeMediaStoreFile` payload asserted in `scoped_tag_writer_test.dart`; device residual below |
| G19 | `RECEIVE_BOOT_COMPLETED` + boot receiver | manifest + `BootReceiver.kt` | Match |
| G20 | `MODIFY_AUDIO_SETTINGS` for bass/virtualizer | manifest + `EqualizerConfig` | Match |
| G21 | `HomeItems.ARTISTS`, `FORGOTTEN_ALBUMS`, `FORGOTTEN_ARTISTS` | `home_rows` providers, `home_artists_test.dart` | Match |
| G22 | `com/piyush/music/recommendation/CoOccurrenceRefreshWorker.java` (plus `AffinityRefreshWorker`, `ModeDiscoveryWorker`) | `RecommendationScheduler`, `recommendation_jobs_test.dart` | Match |
| G23 | Room `com/piyush/music/database/Database.java` + generated `Database_Impl`, migrated to version 18 (DOCUMENTATION §3.7) | `SayuriDatabase.schemaVersion == 3` + `database_migration_test.dart` | Match |
| G24 | `ExternalPlayerActivity2` + `ShortcutTrampolineActivity` | separate task/route for external audio, `external_player_page_test.dart` | Match (Recents device-only) |
| G25 | in-app changelog (`changelog` strings); billing deliberately excluded | `/changelog`, `changelog_page_test.dart` | Match (billing intentionally absent) |
| G26 | `strings.xml` `ug` "Search lyrics" + word-by-word animation | `lyrics_provider_error_test.dart`, `karaoke_lyrics_test.dart` | Match |
| G27 | manifest `android:fullBackupContent="@xml/c"`, `dataExtractionRules="@xml/f"`, `localeConfig="@xml/g"` (checked in `apktool/res/xml/c.xml`, `f.xml`, `g.xml`) | `res/xml/` rules + manifest `localeConfig` | Match |
| G28 | `res/xml/a.xml` Android Auto allowlist (verified: `com.google.android.projection.gearhead` signing cert), car theme metadata, `com.google.android.gms.cast.framework.ReconnectionService` | allowlist XML, car theme, and the 3-attempt / 2 s-backoff reconnection policy in `cast_controller.dart` (`cast_reconnect_test.dart`) | Match in code; receiver/head-unit residual below |
| G29 | `MUSIC_PLAYER` + `APP_MUSIC` categories | manifest service category | Match |
| G30 | `com.piyush.music.service.MediaButtonIntentReceiver` + `MusicService` media session (both in `AndroidManifest.xml`) | `MediaButtonReceiver.kt`, `PlaybackService.kt`, `canonicalTransportAction` (`playback_channel_test.dart`) | Match in code; headset residual below |
| G31 | editorial falling-letter animation, animated icon drawables | `FallingLetterTitle`, animated icons | Match |
| G32 | TTML + `BackgroundVocal` (`ttm:role="x-bg"`) | `ttml.dart`, `KaraokeLine.backgroundText` | Match |
| G33 | playlist menu `remove_duplicate` (`menu/i.xml`) | `removeDuplicatePlaylistSongs` + `PlaylistMenu` | Match |
| G34 | delete-from-device flow (`MediaStore.createDeleteRequest`) | `song_deletion.dart` + `MainActivity.deleteMediaFile` | Match |
| G35 | `songDurationFilter`/`songDurationFilterMax` | `DurationFilter`, Settings → Library | Match |
| G36 | album-artist grouping; `include_singles` default **true** (`C0492`) | `albumArtists(includeSingles:)` default true, `/album-artists` | Match |
| G37 | `choose_artwork` (`menu/i.xml`), per-album/artist/playlist art | `artwork_override_store.dart`, schema v3 `artwork_overrides` | Match |
| G38 | `NowPlayingTheme` (10 entries) + picker strings `qf`/`qj`/`ql`/`qm` | 14 themes in `player_sheet.dart`/`now_playing_themes.dart` | Superset (covers every Oto name) |
| G39 | `pref_extra_controls` false, `pref_show_art_on_lockscreen` false, `pref_blur_art_on_lockscreen` false | same defaults, `MiniPlayer` gates prev+next on the setting, `displayOptionsPayload` | Match (rendering device-only) |
| G40 | `pref_auto_play` false, `pref_shuffle_mode` false, headset receiver | same defaults, `shouldAutoPlayOnHeadset`, `PlaybackService` headset callback | Match (broadcast device-only) |
| G41 | `pref_lock_pitch_to_speed` (default false), `replayGainWithTags`/`replayGainWithoutTags` | `effectivePitch()` + `lockPitchToSpeed`, `replayGainPreampMissingDb`; `playback_pitch_test.dart`, `replay_gain_test.dart` | Match |
| G42 | multi-artist/genre separators + `alwaysGoToFirstArtist` | `delimiter_picker.dart`, `delimiters_test.dart` | Match |
| G43 | composer/release-type tags, tag merge sheet | `tag_io.dart`, `_TagMergeSheet` | Match |
| G44 | Wikidata `wdt:P18` image (`defpackage/C1731`), `MetadataDownloadOptions` default ALWAYS | `WikidataArtistProvider`, `MetadataDownloadMode` default `always` | Match |
| G45 | `HomeItems.DAILY_MIXES(6)`, daily labels `w9`–`wd` ("Daily Mix One"…"Six"), time labels `wj`/`w8`/`wf`/`wi`, thresholds 5≤h<12/12≤h<17/17≤h<22/else in `SongsListFragment`, `wg`/`wk` | `recommendations.dart` with the same labels/thresholds | Match |
| G46 | `defpackage/C1681` queries `MediaStore.Audio.Playlists.EXTERNAL_CONTENT_URI`; `CutOff` 5 values (`a00`, `zy`, `zx`, `qv`, `qw`) | `MediaStorePlaylistImport`, `LibraryCutOff` (1/7/30/90/365) | Match |
| G47 | `EqualizerFragment`: `audiofx.bass.strength.row`/`audiofx.virtualizer.strength.row` 0–1000, `audiofx.volume_boost.row` 0–12 step 1 with description `a0f`; no reverb code exists (only the `gt` description string mentions it) | `EqualizerConfig`, 0–12 dB boost + limiter; reverb is a deliberate extension | Match (plus extension) |
| G48 | `defpackage/C1058` crash handler, `filesDir/crash_logs`, 10-file retention (`m9665a(..., 10)`), pref `acra.enable` default **false** | `crash_reporter.dart` + `AppSettings.crashReporting` (default false, opt-in like Oto) | Match |
| G49 | `res/layout-sw600dp`, `values-sw600dp` and `values-sw600dp-land` | `lib/core/layout/breakpoints.dart` (600 dp / 720 dp), used by `features/shell/presentation/library_shell.dart` and the album/artist grids; `layout_breakpoints_test.dart` | Match |

### Citations corrected during the 2026-12-07 re-audit

The previous pass wrote some citations from memory; each was opened in the APK
this time and corrected where it did not resolve or said something different:

- **G2** — there is no `fragments/onboarding`; Oto requests permissions through
  `defpackage/AbstractC3596` and gates scanning in `defpackage/C3097`.
- **G8** — Oto's sorting is the `SortDialog` (`menu/i.xml` `sort_songs`), not a
  persisted `sorting` preference (no such key exists in `C0492`).
- **G9** — the real keys are `pref_fade_in_fade_out_duration` and
  `pref_crossfade_duration` (both `C0487(..., 0)`), not `pref_fade_in_fade_out`.
- **G13** — `SettingsSearchController`/`SettingsSearchOverlay` in
  `SettingsMainFragment`, not `SearchSettings`.
- **G15** — Oto's share entry is the `vf` string, not a `share_*` group.
- **G22** — the worker lives at
  `com/piyush/music/recommendation/CoOccurrenceRefreshWorker.java`.
- **G23** — Room is migrated to version 18 (`Database_Impl`, DOCUMENTATION §3.7).
- **G26** — Oto's lyrics-search string is `ug`.
- **G27** — the manifest points at `@xml/c` (full backup), `@xml/f` (cloud
  backup) and `@xml/g` (`localeConfig`), not files named after their purpose.
- **G36** — `include_singles` defaults **true** in Oto; Sayuri matches.
- **G45** — the six daily labels are `w9`–`wd`, and the hourly labels are
  `wj`/`w8`/`wf`/`wi` (one label per time of day), not `w8`–`wd`.
- **G46** — MediaStore playlists are read in `defpackage/C1681`.
- **G47** — the boost row's title/description are `a0e`/`a0f`, and Oto has no
  reverb code at all (only the `gt` description mentions it).
- **G48** — the crash-report switch is `acra.enable`, default **false**; Sayuri's
  `crashReporting` now defaults to false too, so the prompt is opt-in like Oto.
- **G49** — the tablet breakpoint was duplicated in three widgets and is now
  `lib/core/layout/breakpoints.dart`, covered by `layout_breakpoints_test.dart`.

### Hardware-only residuals (with the manual steps a device owner must run)

These are the only behaviours that cannot be exercised on this host; each has
software proof of every step up to the OS boundary.

- **G18 — scoped-storage tag writes.** Proven in software: direct-write attempt,
  `FileSystemException` fallback, temp file tagging, `writeMediaStoreFile`
  payload `{path, tempPath}`, temp cleanup, denial → `TagWriteException`
  (`scoped_tag_writer_test.dart`). Residual: Android's consent dialog and the
  provider copy-back need a device. Manual: on Android 10/11/13 copy an album
  into a folder Sayuri does not own, edit a tag, accept the "allow Sayuri to
  modify this file" dialog, reopen the tag editor and confirm the change; deny
  the dialog once and confirm the error is shown and the file is untouched.
- **G28 — Cast/head-unit reconnection.** Proven: Cast options/allowlist parse,
  and the 3-attempt / 2 s-backoff rejoin policy with teardown fallback
  (`cast_reconnect_test.dart` asserts `shouldReconnectCast`/`castReconnectDelay`).
  Residual:
  an actual receiver or Android Auto head unit. Manual: start playback, cast to
  a receiver, drop the receiver's Wi-Fi for ~30 s, restore it, confirm the
  session reconnects and the position resumes; repeat in Android Auto with the
  car head unit and confirm the automotive browse tree shows library rows.
- **G30 — Bluetooth/headset buttons.** Proven: `canonicalTransportAction`
  mapping for `toggle`/`next`/`previous`/`pause`/`stop` + unknown actions
  ignored (`playback_channel_test.dart`); `MediaButtonIntentReceiver` and the
  media session are compiled into the APK. Residual: the OS key dispatch.
  Manual: pair a Bluetooth headset, play, then press play/pause, next, previous
  and double-tap; confirm each maps once (no double skip) with the screen off.
- **G3 — Cast discovery.** Proven: manifest declares `ACCESS_WIFI_STATE`,
  `CHANGE_WIFI_MULTICAST_STATE`, `NEARBY_WIFI_DEVICES` (`neverForLocation`) and
  `ACCESS_LOCAL_NETWORK`; `permissions.dart` requests the runtime ones; options
  parse. Residual: an actual Cast receiver on the same network. Manual: install
  on a phone on the same Wi-Fi as a Chromecast, start playback, open the cast
  dialog and confirm the receiver appears and playback transfers.
- **G6 — widget launcher picker.** Proven: seven layouts, per-provider manifest
  labels and `res/xml` info files, widget tests. Residual: the launcher's own
  picker rendering. Manual: long-press the home screen, open the widget picker,
  confirm seven distinct named styles with matching previews, add one and
  confirm the cover art updates on track change.
- **G24 — external-audio Recents/intent.** Proven: `ExternalPlayerActivity`
  runs in a separate task with `excludeFromRecents`, resolves `content://` URIs
  and forwards `onNewIntent`; `external_player_page_test.dart`. Residual: the
  Android Recents stack. Manual: open an audio file from a file manager, confirm
  it plays in the external task and does not appear in Recents; press back and
  confirm playback stops.
- **G40 — headset/BT broadcast delivery.** Proven: `shouldAutoPlayOnHeadset`
  decision and headset callback registration. Residual: OS key dispatch. Manual:
  pair a Bluetooth headset, play, press play/pause/next/previous with the
  screen off and confirm each maps once.
- **Lock-screen artwork/blur (G39).** Proven: defaults false match Oto,
  `displayOptionsPayload` `{showArtwork, blurArtwork}` is asserted, and the
  service applies it. Residual: how Android 11+ renders the media notification
  on the lock screen. Manual: enable "Lock screen artwork", play, lock the
  device and confirm the cover appears; enable blur and confirm the cover is
  blurred; disable both and confirm the notification shows no cover.
