# Sayuri → Oto Music 1:1 Parity Roadmap

## Phase 1: Initial Investigation & Audit (Complete)
- [x] Mapped Sayuri codebase (`.planning/codebase/STACK.md`, `INTEGRATIONS.md`, `ARCHITECTURE.md`, `STRUCTURE.md`, `CONVENTIONS.md`, `TESTING.md`, `CONCERNS.md`)
- [x] Inspected `/home/ameya/oto-music-decompiled` (activities, fragments, `MusicService`, `MediaSessionCompat`, `MediaItemMenuDialog`, `SelectionDelegate`, `SettingsMainFragment`, `SubSettingParentFragment`, `TagEditorFragment`)
- [x] Inspected `/home/ameya/oto-music-plus-ui-flutter-reimplementation` (`lib/`, `replica/`, `tokens.json`, `components.md`)
- [x] Created `replica/recon.md` and `replica/features.csv`

## Phase 2 / P0: Critical Correctness (Playback, Android Notification, Database, Bulk Ops)
- [ ] **P0-1: Fix `PlayerController` state & engine sync bugs**
  - Fix `_syncFromEngine()` latching `playing: _engine.isPlaying && state.playing`
  - Fix `SystemAudioEngine.play()` / `FfmpegAudioEngine._waitForDuration()`
  - Fix `_fadeTimerRamp` awaiting a `Completer` and cancelling safely on `clearQueue`/`disposeController`/`pause`/`resume`
  - Fix `_beginCrossfade` synchronous `_crossfadeStarting` guard, `_advancing` guard in `_onTick`, `_cancelCrossfade` in `jumpToIndex`/`removeFromQueue`, and null-safe `current` in `skipToNext`
  - Refresh/prune `PlayerController` queue when `libraryRevisionProvider` changes (sync `isFavorite`, tag edits, deletions, blacklisting)
- [ ] **P0-2: Fix Android `PlaybackService`, `MainActivity`, & `native_media_session.dart`**
  - Throttle/diff `native_media_session.dart` pushes (track/play-state/favorite change + 1 Hz position tick while playing)
  - Cache blurred bitmap & dominant color in `MainActivity` per `artworkPath`
  - Fix `PlaybackService` startup race (flush initial state when service binds/creates)
  - Fix `ACTION_STOP` / swipe-away dismissal re-posting notification on `STATE_PAUSED` (track user-dismissed flag cleared on `STATE_PLAYING` or track change)
  - Clear `PlaybackBridge.channel` / `activity` in `MainActivity.onDestroy`
  - Fix Android 11+ `deleteMediaFile` (`createDeleteRequest` `RESULT_OK` means already deleted) and add batch `deleteMediaFiles(paths)`
  - Fix `PlaybackService.onLoadChildren` (`notifyChildrenChanged(ROOT_ID)` in `updateLibrary`, remove 500-song cap or paginate)
- [ ] **P0-3: Fix Bulk Operations & Database Consistency**
  - Add batch `setFavorites(List<int> ids, bool favorite)` and `blacklistSongs(List<String> paths, bool blacklisted)` in `SayuriDatabase` & `LibraryActions` (single SQLite transaction, single `_bump()`)
  - Wrap `addToPlaylist` in `transaction()`
  - Chunk `songsByIds` at 900 IDs
  - Fix N+1 queries in `forgottenAlbumsProvider` / `forgottenArtistsProvider`
  - Fix `ScanController.scanAll` race, `ScanController.cancel()`, and `_warmMediaStoreArtwork` `_bump()`

## Phase 3 / P1: Missing Functionality (Context Menus, Album Tag Editor, Selection Mode)
- [ ] **P1-1: Complete Album, Artist, & Genre Context Menus (`MediaItemMenuDialog` parity)**
  - Create `AlbumMenuSheet` (Play, Shuffle, Play next, Add to queue, Add to playlist, Pin/Unpin, Go to artist, Edit album tags, Choose artwork, Blacklist album, Share, Delete from device)
  - Create `ArtistMenuSheet` (Play, Shuffle, Play next, Add to queue, Add to playlist, Choose artwork, Share, Delete from device)
  - Create `GenreMenuSheet` (Play, Shuffle, Play next, Add to queue, Add to playlist, Pin/Unpin, Share)
  - Wire long-press and `⋮` menu on `AlbumsPage`, `AlbumDetailPage`, `ArtistsPage`, `ArtistDetailPage`, `AlbumArtistsPage`, `GenresPage`
- [ ] **P1-2: Dedicated Album-Level Tag Editing & Album Blacklisting**
  - Support `album` mode in `TagEditorPage` (matching Oto's `C6393`: edits Album, Album Artist, Genre, Year, Release Type, Artwork across all album tracks without overwriting per-track Title/Track/Disc/Composer)
  - Implement batch album blacklisting in `LibraryActions` / `SayuriDatabase` using album key `(album, album_artist/artist)` track IDs/paths in a single transaction + single `_bump()`
- [ ] **P1-3: Complete Multi-Selection Mode Across All Library Screens**
  - Wire `SelectionController` / long-press selection in `AlbumDetailPage`, `ArtistDetailPage`, `PlaylistDetailPage`, `GenresPage` detail, `FoldersPage`, `SearchPage`
  - Scope "Select all" to the active list's songs
  - Add "Delete from device", "Share", and "Remove from playlist" (in playlist detail) to selection toolbar; clear selection after actions

## Phase 4 / P2: 1:1 UI & Navigation Parity
- [ ] **P2-1: Navigation Drawer 1:1 Parity (`C0852e` / `layout/ij` / `layout/eo`)**
  - Hero now-playing header (blurred artist/album bg, scrim, 56dp art, title/subtitle) or "Sayuri" when idle
  - 360dp clamped width, 28dp right-corner radius, item counts (Library, Folders, Playing queue), active item bold + pill highlight
  - Include Library, Folders, Playing queue, Equalizer, Listening stats, Scan media, Settings, Backup & restore, What's new, About
- [ ] **P2-2: Settings & Sub-Settings 1:1 Parity (`SettingsMainFragment` + `SubSettingParentFragment`)**
  - Group Settings into Oto's 4 categories: Look & feel (Themes & Colors, Now playing, Customization), Content (Library, Playlists, Images), Playback (Audio), App (Backup & restore, About)
  - Match sub-settings layouts and dialogs (`SortDialog` with direction switch, `PreampDialog` dual `-15..+15 dB` 0.2dB seekbars, `BlacklistDialog` filters view, `SelectGridCountDialog`)
- [ ] **P2-3: Visual Polish & Dead Code Cleanup**
  - Remove `lib/features/albums/presentation/album_detail_page.dart.bak` and dead `_SearchOverlay` in `library_shell.dart`
  - Verify typography, spacing, radii, and light/dark/AMOLED themes across Song/Album/Artist rows, MiniPlayer, NowPlaying, and Dialogs

## Phase 5 / P3: Testing, Verification, Builds & Final Audit
- [ ] Write unit & widget tests for all new/fixed behaviors (engine sync, fade timer, crossfade concurrency, bulk blacklist/favorite/delete, album menus, album tag editing, selection mode, drawer, settings)
- [ ] Run `dart format`, `flutter analyze`, `flutter test`, `flutter build linux --debug`, `flutter build apk --debug`, and Linux integration tests
- [ ] Complete final audit and deliver the 11-part report

## Phase 6: Mandatory Bug Fixes, Parity & Verification (2026-12-10)
- [x] **21.1 Lyrics provider integration & automatic fallback**: `LrclibProvider` (`/api/get` + `/api/search`), `NeteaseProvider` (candidate validation), `KugouProvider` (ms duration + fallback), `LyricsTrackMatcher`, `LyricsCache` (deduplication, non-destructive cache, cancellation), and `LyricsPanel` track-change reset (`test/lyrics_provider_fallback_test.dart`).
- [x] **21.2 Audio-only media indexing**: Removed video extensions from `AudioFormat`, added `AudioFormat.isSupportedAudioFile` magic-byte classifier, filtered `video/*` MIME in `MediaStoreScanner.kt`, and added DB v4 migration + `purgeNonAudioSongs()` (`test/audio_only_indexing_test.dart`, `test/database_migration_test.dart`).
- [x] **21.3 Folder browsing & blacklisting**: Added `MainActivity.pickDirectoryTree` (`ACTION_OPEN_DOCUMENT_TREE`), `FilePicker.pickDirectory` system picker, normalized blacklist paths, and auto-rescan on un-blacklist (`test/folder_blacklist_browser_test.dart`).
- [x] **23.1 Android notification artwork**: Set both `METADATA_KEY_ALBUM_ART` and `METADATA_KEY_ART`, 512 px cap, `content://`/folder/fallback-icon decoding (`MainActivity.kt`, `PlaybackService.kt`; compiled into APK, pending physical device).
- [x] **23.2 Home-screen widgets & previews**: Added shared `SayuriWidgetSpec` (`lib/features/settings/data/widget_specs.dart`), rebuilt all 7 previews in `WidgetsPreviewPage`, fixed `md2`/`md3`/`md5` XML cell sizes & `resizeMode` (`test/widgets_preview_test.dart`; launcher verification pending physical device).
- [x] **Post-review fixes**: Fixed 2.5 px bottom `RenderFlex` overflow in `sliding_player_overlay.dart` (`test/player_overlay_navigation_test.dart`) and wired the volume slider to Android `AudioManager.STREAM_MUSIC` + hardware volume button sync (`MainActivity.kt`, `player_controller.dart`, `native_media_session.dart`).
- [x] **22 & 23.3 Persistent docs**: Updated `docs/STATUS.md`, `docs/ARCHITECTURE.md`, `docs/FEATURE_PARITY.md`, `docs/BUG_TRACKER.md`, `docs/ARCHITECTURE_AUDIT.md`, `docs/TEST_RESULTS.md`, and `.planning/*`.
