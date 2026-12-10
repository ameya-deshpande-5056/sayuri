</Testing Patterns>
<Codebase Concerns>
**Analysis Date:** 2026-12-10

## Tech Debt

**Stray backup file in albums feature:**
- Issue: An unreferenced `.bak` file (`album_detail_page.dart.bak`) is committed alongside `album_detail_page.dart`.
- Files: `lib/features/albums/presentation/album_detail_page.dart.bak`
- Impact: Clutters the source tree and can mislead searches or refactoring tools.
- Fix approach: Delete `lib/features/albums/presentation/album_detail_page.dart.bak`.

**Dead in-shell search overlay code:**
- Issue: `_LibraryShellState` maintains `_searching`, `_searchController`, `_searchFocus`, `_searchAppBar`, and `_SearchOverlay`, but the search bar in `_appBar` navigates via `context.push('/search')` instead of toggling `_searching`.
- Files: `lib/features/shell/presentation/library_shell.dart` (lines 33-35, 69-73, 121-124, 138, 176-179, 243, 275-305, 524-654)
- Impact: ~160 lines of unreachable UI and controller state are retained and disposed in `LibraryShell`.
- Fix approach: Remove the dead `_SearchOverlay` and `_searchAppBar` code from `lib/features/shell/presentation/library_shell.dart` or wire the search bar to a single search surface.

**Empty `ScanController.cancel()` stub:**
- Issue: `ScanController.cancel()` is an empty no-op method with a comment claiming the next pass checks a flag, but no cancellation flag exists on `ScanController` or `ScanRunner`.
- Files: `lib/features/library/data/library_providers.dart` (lines 460-474, 600-603)
- Impact: Any UI or caller invoking `cancel()` cannot abort a running library scan.
- Fix approach: Add a `CancellationToken` / `bool _cancelled` checked inside `MediaScanner.scan` and `ScanController.run`.

**SystemAudioEngine silently ignores equalizer configuration:**
- Issue: `SystemAudioEngine.setEqualizer` is an empty `async {}` no-op.
- Files: `lib/features/player/data/system_audio_engine.dart` (lines 131-135)
- Impact: Switching `PlaybackEngine` to `system` disables EQ, preamp, bass boost, virtualizer, and reverb without warning.
- Fix approach: Either surface a UI notice when `PlaybackEngine.system` is active or wire Android `Equalizer`/`DynamicsProcessing` effects.

## Known Bugs

**Crossfade race condition spawns multiple concurrent decoders:**
- Issue: `_onTick()` (every 250ms) calls `unawaited(_beginCrossfade(next, fade))` when `_crossfading` is `false`. Inside `_beginCrossfade`, `_crossfading = true` is only set *after* `await incoming.load(song.path)` and `await incoming.play()` complete. Subsequent 250ms ticks while `load()` is awaiting see `_crossfading == false` and launch additional `_beginCrossfade` calls, leaking `AudioEngine` instances and playing overlapping audio.
- Files: `lib/features/player/data/player_controller.dart` (lines 655-693)
- Impact: Duplicate audio streams, leaked `FfmpegAudioEngine` / `libmpv` players, and orphaned `_incoming` references.
- Fix approach: Set a `_crossfadeStarting` guard synchronously before `await incoming.load(...)` and clear it in `finally` / `_cancelCrossfade`.

**Pause/resume fade timer does not await completion and leaks across engine release:**
- Issue: `_fadeTimerRamp` is `Future<void> ... async` but starts a `Timer.periodic` without awaiting a `Completer`, returning immediately. In `pause()`, `await _fadeTimerRamp(...)` returns on the same frame and `await _engine.pause()` hard-cuts playback before the ramp runs; the timer continues firing `setVolume` afterward. Furthermore, `_fadeTimer` is never cancelled in `clearQueue()`, `_releaseEngine()`, or `disposeController()`, and its callback accesses `_engine` (which lazily calls `_bootEngine()` if `_engineInstance` was released).
- Files: `lib/features/player/data/player_controller.dart` (lines 352-380, 481-487, 808-835, 842-861)
- Impact: Pause fade-out never plays audibly; `clearQueue()` or `disposeController()` mid-fade can boot a new `libmpv` instance right before isolate teardown.
- Fix approach: Await a `Completer` in `_fadeTimerRamp`, cancel `_fadeTimer` on any state transition (`playQueue`, `pause`, `resume`, `clearQueue`, `disposeController`), and use `_engineInstance?.setVolume(...)` inside the timer callback.

**Crossfade not cancelled on `jumpToIndex` or `removeFromQueue`:**
- Issue: `playQueue`, `pause`, `skipToNext`, `skipToPrevious`, and `_load` call `_cancelCrossfade()`, but `jumpToIndex` and `removeFromQueue` do not.
- Files: `lib/features/player/data/player_controller.dart` (lines 439-466)
- Impact: Jumping to another track or removing the current track during a crossfade leaves `_incoming` playing and can promote it on the next tick.
- Fix approach: Call `await _cancelCrossfade()` at the start of `jumpToIndex` and `removeFromQueue`.

**Null-bang crash in `skipToNext` when `current` is null:**
- Issue: `if (next == null || !next.hasCurrent) { _history.add(current!); ... }` force-unwraps `current!` even though `current` is only checked for null on line 390 and line 403 (`if (current != null)`).
- Files: `lib/features/player/data/player_controller.dart` (lines 389-403)
- Impact: Throws a `TypeError` if `skipToNext` is invoked when `state.queue.current` is null.
- Fix approach: Guard with `if (current != null) _history.add(current);`.

**Stale `Song` metadata and `isFavorite` in `PlayerController` queue:**
- Issue: `PlayerState.queue` stores `Song` value objects captured when playback started. `LibraryActions.toggleFavorite`, tag edits, `deleteFromDevice`, and `setSongBlacklisted` update SQLite and bump `libraryRevisionProvider`, but never refresh `PlayerController`'s `PlayQueue` or `state.current`.
- Files: `lib/features/library/data/library_providers.dart` (lines 906-941), `lib/features/player/data/native_media_session.dart` (lines 60-64, 197-210), `lib/features/player/presentation/player_sheet.dart` (lines 159-161)
- Impact: `native_media_session.dart` reads `state.current.isFavorite` when handling the `'favorite'` command and when building `mediaStatePayload`, so widget/notification favorite toggles get stuck on the initial `isFavorite` value and `PlaybackService.latestIsFavorite` never updates. Deleted or blacklisted songs also remain in `PlayQueue`.
- Fix approach: Add a method on `PlayerController` to refresh/prune `PlayQueue` entries from the database when `libraryRevisionProvider` bumps.

**Notification swipe-away / Stop action immediately re-posts notification:**
- Issue: In `PlaybackService.onStartCommand`, `ACTION_STOP` (used by both the notification cancel button and `setDeleteIntent` swipe-away) sends `PlaybackBridge.send("pause")` and cancels the notification. When Flutter executes `pause()`, `native_media_session.dart` pushes `playing: false` back to `MainActivity.pushState`, which calls `PlaybackService.update` with `STATE_PAUSED` — immediately re-posting the notification via `NotificationManager.notify(NOTIFICATION_ID, notification)`.
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt` (lines 154-158, 192-196, 277, 305), `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 206-215)
- Impact: Users cannot dismiss the paused playback notification on Android; swiping it away or tapping close causes it to reappear.
- Fix approach: Track a user-dismissed flag in `PlaybackService` (cleared only when transitioning to `STATE_PLAYING` or a new track) or send a distinct `"stop"` action that clears/stops playback.

**Android 11+ `deleteMediaFile` reports failure after successful deletion:**
- Issue: On Android 11+ (`Build.VERSION_CODES.R`), `MainActivity.deleteMediaFile` launches `MediaStore.createDeleteRequest`, which already deletes the media item when the user grants consent. In `onActivityResult`, `MainActivity` then calls `contentResolver.delete(uri, null, null) > 0`, which returns `0` because the row is already gone, returning `false` to `SongDeletionService`.
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 491-502, 588-603), `lib/features/library/data/song_deletion.dart` (lines 30-47)
- Impact: `SongDeletionService.deleteSongs` treats successfully deleted files on Android 11+ as failed, leaving deleted songs in the Sayuri SQLite database and showing an error SnackBar.
- Fix approach: On API >= R, treat `resultCode == Activity.RESULT_OK` from `createDeleteRequest` as `true` without calling `contentResolver.delete` again (only call `contentResolver.delete` for API 29 `RecoverableSecurityException`).

**Android Auto / Wear OS `onLoadChildren` returns stale library and uses wrong refresh signal:**
- Issue: `PlaybackService.onLoadChildren` triggers `PlaybackBridge.requestLibrary()` asynchronously and immediately calls `result.sendResult(library)` with the old/empty list. When Flutter responds via `updateLibrary`, `PlaybackService` calls `session.sendSessionEvent("libraryChanged", null)` instead of `notifyChildrenChanged(ROOT_ID)`. Additionally, `native_media_session.dart` caps the library at `.take(500)`.
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt` (lines 128-144, 240-243), `lib/features/player/data/native_media_session.dart` (lines 138-153)
- Impact: Android Auto and Wear OS clients initially receive an empty or stale library and are not notified via the standard `MediaBrowserServiceCompat.notifyChildrenChanged` callback when items arrive. Libraries > 500 songs are truncated.
- Fix approach: Call `result.detach()` in `onLoadChildren` (or call `notifyChildrenChanged(ROOT_ID)` in `updateLibrary`).

**`PlaybackService` startup race drops initial state push:**
- Issue: `MainActivity.configureFlutterEngine` calls `startService(Intent(this, PlaybackService::class.java))` (twice: lines 65 and 158), which starts the service asynchronously. `native_media_session.dart` listens with `fireImmediately: true`, so the initial `'state'` call arrives while `PlaybackService.instance` is still `null` and is silently dropped.
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 65, 158, 215), `lib/features/player/data/native_media_session.dart` (lines 171-173)
- Impact: Initial playback/display state pushed at engine boot is lost if `PlaybackService.onCreate` has not completed yet.
- Fix approach: Cache latest `PlaybackStateCompat`/`MediaMetadataCompat` in `PlaybackService` companion or bind/flush when `PlaybackService.onCreate` runs.

**`ScanController.scanAll` and `run` have an async race before `state.running = true`:**
- Issue: `scanAll()` checks `if (state.running) return;`, awaits `candidateScanFolders()`, and calls `run(roots)`, which awaits `requestStoragePermission` *before* setting `state = ScanState(running: true, ...)`. Two calls during startup or permission prompt both pass the guard.
- Files: `lib/features/library/data/library_providers.dart` (lines 476-498)
- Impact: Concurrent scans can run simultaneously, duplicating MediaStore/disk walks and SQLite upserts.
- Fix approach: Set `state = state.copyWith(running: true)` synchronously before any `await` in `scanAll`/`run`.

**MediaStore background artwork warming never refreshes UI providers:**
- Issue: `ScanController._defaultScanRunner` launches `unawaited(_warmMediaStoreArtwork(database, entries, artworkDir))` which writes `artwork_path` to SQLite via `updateSongsArtworkBatch`, but never bumps `libraryRevisionProvider` upon completion.
- Files: `lib/features/library/data/library_providers.dart` (lines 577, 605-672)
- Impact: Newly scanned albums/songs show placeholder artwork until the user performs another library mutation or restarts the app.
- Fix approach: Bump `libraryRevisionProvider` after `updateSongsArtworkBatch` writes new paths.

## Performance Bottlenecks

**4 Hz unthrottled `MethodChannel` + bitmap blur + pixel scan + notification rebuild on Android:**
- Problem: `PlayerController._onTick()` updates `PlayerState` every 250ms. `native_media_session.dart` listens to `playerControllerProvider` without filtering or throttling and invokes `'state'` 4 times per second (even when paused). On each call, `MainActivity.pushState` runs `blurred(it)` (if `blurArtwork` is enabled, as `artwork` caches only the unblurred bitmap) and `extractDominantColor(cover)` on the main thread, and `PlaybackService.update` calls `buildNotification` and `startForeground` / `NotificationManager.notify` 4 times per second.
- Files: `lib/features/player/data/native_media_session.dart` (lines 171-173), `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 161-216, 280-319), `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt` (lines 164-202)
- Cause: Unlike `now_playing_widget.dart` (which throttles updates to 1 Hz or metadata/play-state changes), `native_media_session.dart` forwards every `PlayerState` emission directly to Android.
- Improvement path: Throttle/diff `'state'` pushes in `native_media_session.dart` (only push on track/play-state/favorite change or 1 Hz position updates while playing), cache the blurred bitmap and dominant color per `artworkPath` in `MainActivity`, and only call `startForeground`/`notify` in `PlaybackService` when track metadata or `STATE_PLAYING`/`STATE_PAUSED` actually changes.

**N+1 database queries in `forgottenAlbumsProvider` and `forgottenArtistsProvider`:**
- Problem: Both providers iterate over every album/artist and issue `await database.song(songId)` per song ID in nested loops.
- Files: `lib/features/library/data/library_providers.dart` (lines 204-248)
- Cause: Per-ID `SELECT` queries instead of a single joined/aggregated query or `songsByIds` batch.
- Improvement path: Load `database.songs()` once or query `MAX(last_played_at)` grouped by album/artist in SQL.

**Sequential DB writes and provider invalidations for bulk selection actions:**
- Problem: Selection mode's Favourite and Blacklist actions loop over `selectedSongs` and `await` `actions.toggleFavorite(song)` / `actions.setSongBlacklisted(song.path, true)` one by one, each triggering a separate SQLite write and `_bump()` (rebuilding all library providers N times). Similarly, `SayuriDatabase.addToPlaylist` runs N individual `INSERT OR IGNORE` statements outside a transaction.
- Files: `lib/features/shell/presentation/library_shell.dart` (lines 368-389), `lib/core/database/sayuri_database.dart` (lines 881-907)
- Cause: Missing batch methods in `LibraryActions` and missing `transaction()` wrapper in `addToPlaylist`.
- Improvement path: Wrap `addToPlaylist` in `transaction(() async { ... })` and add batch `setFavorites` / `blacklistSongs` methods to `LibraryActions` that commit once and bump `libraryRevisionProvider` once.

**Sequential per-song Android MediaStore consent dialogs on bulk delete:**
- Problem: `SongDeletionService.deleteSongs` loops over `songs` and invokes `PlaybackChannel.instance.deleteMediaFile(song.path)` one file at a time.
- Files: `lib/features/library/data/song_deletion.dart` (lines 30-47), `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 477-523)
- Cause: `deleteMediaFile` only accepts a single `path`, even though `MediaStore.createDeleteRequest` on Android 11+ accepts `List<Uri>`.
- Improvement path: Add a batch `deleteMediaFiles(List<String> paths)` method on `com.sayuri/playback` so Android 11+ shows a single system consent dialog.

## Fragile Areas

**`PlaybackBridge` lifecycle when Android destroys `MainActivity`:**
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackBridge.kt` (lines 19-40), `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` (lines 57-71), `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt` (lines 78-89, 146-161)
- Why fragile: `MainActivity.onDestroy` does not clear `PlaybackBridge.channel` or `PlaybackBridge.activity`. If the user swipes the app from Recents while `PlaybackService` (`START_STICKY`) is alive or restarted by Android Auto/Bluetooth, `PlaybackBridge.channel` points to a detached `FlutterEngine` (or is `null`), causing media-button and MediaSession callbacks to fail silently.
- Safe modification: Clear `PlaybackBridge.channel` in `MainActivity.onDestroy` when the engine detaches, and document/handle headless or activity-relaunch behavior.

**Unawaited `_advanceAfterCompletion` overlaps with 250ms `_onTick`:**
- Files: `lib/features/player/data/player_controller.dart` (lines 587-625, 638-652)
- Why fragile: `_onTick` invokes `_advanceAfterCompletion()` without awaiting it. While `_load(advanced.current!)` is awaiting (which can take up to 5s in `FfmpegAudioEngine._waitForDuration`), `_onTick` continues firing every 250ms, reading the previous engine's `position`/`duration` and calling `_scheduleCrossfade`.
- Safe modification: Gate `_onTick` with an `_advancing` flag while `_advanceAfterCompletion` is in flight.

**`FfmpegAudioEngine._waitForDuration` busy-polls up to 5 seconds:**
- Files: `lib/features/player/data/media_kit_engine.dart` (lines 132-138, 186)
- Why fragile: `load()` blocks in a 50ms polling loop for up to 5 seconds if a stream/file reports zero duration, stalling track transitions and `PlayerController._load`.
- Safe modification: Listen to `_player.stream.duration.firstWhere((d) => d > Duration.zero)` with a shorter timeout and early exit if disposed or errored.

## Scaling Limits

**`SayuriDatabase.songsByIds` exceeds SQLite's 999 bind-parameter limit:**
- Current capacity: 999 song IDs per query (`WHERE id IN ($placeholders)`).
- Limit: Loading a playlist or album with >= 1,000 songs throws `SQLiteException: too many SQL variables` (unlike `removeSongs`, which chunks at 900).
- Scaling path: Chunk `songsByIds` at 900 IDs in `lib/core/database/sayuri_database.dart` (lines 406-418).

**Android Auto / Wear OS library capped at 500 songs:**
- Current capacity: 500 tracks (`take(500)`).
- Limit: Libraries with more than 500 songs silently omit tracks beyond index 500 from `MediaBrowserServiceCompat` browsing.
- Scaling path: Support paginated/hierarchical `MediaBrowserServiceCompat` browsing (`albums`/`artists`/`songs` nodes) in `lib/features/player/data/native_media_session.dart` (line 141) and `PlaybackService.kt`.

## Dependencies at Risk

**`media_kit` FFI callback-after-delete hazard (`media-kit#1477`):**
- Risk: If any `FfmpegAudioEngine` or `_incoming` crossfade engine survives Flutter engine teardown on Android, libmpv aborts the process with `"Callback invoked after it has been deleted"`.
- Impact: Crash on exit if any timer (`_fadeTimer`), crossfade task (`_beginCrossfade`), or un-registered engine outlives `EngineRegistry.disposeAll()`.
- Migration plan: Ensure every `FfmpegAudioEngine` creation path is guarded against `_disposed` and all timers/async crossfade tasks are cancelled before `EngineRegistry.disposeAll()`.

## Missing Critical Features

**Missing Album, Artist, Album Artist, and Genre context menus:**
- Problem: `albums_page.dart` (list and grid tiles), `artists_page.dart` (list and grid tiles), `album_artists_page.dart`, and `genres_page.dart` only support `onTap` navigation to detail pages. There is no `onLongPress` or `⋮` menu on album/artist/genre items to Play, Shuffle, Play next, Add to queue, Add to playlist, or Delete/Blacklist.
- Files: `lib/features/albums/presentation/albums_page.dart` (lines 118-157, 209-230), `lib/features/artists/presentation/artists_page.dart` (lines 112-154, 166-200), `lib/features/artists/presentation/album_artists_page.dart`, `lib/features/genres/presentation/genres_page.dart`
- Blocks: One-tap/long-press queue and playlist actions from collection views without drilling into detail pages.

**Selection mode limited to `SongsPage` and `LibraryShell`:**
- Problem: `selectionProvider` is only wired in `songs_page.dart` and `library_shell.dart`. Detail pages (`album_detail_page.dart`, `artist_detail_page.dart`, `playlist_detail_page.dart`), `folders_page.dart`, and `search_page.dart` do not support multi-select. Additionally, `_selectionAppBar`'s "Select all" (`library_shell.dart:325`) selects every song in `allSongsProvider` regardless of context, and `_selectionAppBar` lacks a "Delete from device" action and does not clear selection after "Play next" / "Add to queue".
- Files: `lib/features/shell/presentation/library_shell.dart` (lines 307-392), `lib/features/songs/presentation/songs_page.dart` (lines 34, 135-141), `lib/features/albums/presentation/album_detail_page.dart`, `lib/features/artists/presentation/artist_detail_page.dart`, `lib/features/playlists/presentation/playlist_detail_page.dart`
- Blocks: Multi-select bulk operations on albums, artists, playlists, folders, and search results, as well as bulk delete from selection mode.

## Test Coverage Gaps

**`PlayerController` crossfade concurrency, pause fade timer, and queue-sync edge cases:**
- What's not tested: Concurrent `_onTick` calls during `_beginCrossfade` `load()`, `_fadeTimerRamp` completion before `pause()`, `clearQueue()` cancelling `_fadeTimer`, `jumpToIndex`/`removeFromQueue` cancelling crossfade, and `PlayerState.current` refreshing after `toggleFavorite` or `deleteFromDevice`.
- Files: `lib/features/player/data/player_controller.dart`, `test/crossfade_test.dart`, `test/pause_fade_test.dart`
- Risk: Regressions in playback lifecycle, leaked `AudioEngine` instances, and stale notification/widget state.
- Priority: High

**Android `MainActivity` / `PlaybackService` notification & scoped-storage deletion contracts:**
- What's not tested: `onActivityResult` for `REQUEST_DELETE_MEDIA` on API >= 30 (`createDeleteRequest`), `ACTION_STOP` notification dismissal vs `STATE_PAUSED` re-post, and `onLoadChildren` async `updateLibrary` notification. (No Kotlin unit tests exist under `android/app/src/test/`).
- Files: `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt`, `android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt`
- Risk: Platform-specific regressions on Android 11+ devices go undetected until manual hardware testing.
- Priority: High

**`LibraryShell` selection mode & `SayuriDatabase.songsByIds` > 999 IDs:**
- What's not tested: `_selectionAppBar` bulk actions (clearing selection, bulk favorite/blacklist, scoped Select All) and `songsByIds` with > 999 IDs.
- Files: `lib/features/shell/presentation/library_shell.dart`, `lib/core/database/sayuri_database.dart`
- Risk: SQLite crash on large playlists and broken selection UX.
- Priority: Medium

---

*Concerns audit: 2026-12-10*
