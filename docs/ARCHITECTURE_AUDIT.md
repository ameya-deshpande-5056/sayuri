# Architecture Audit

## Lyrics Resolution Pipeline (`lib/features/lyrics/data/lyrics_providers.dart`)
- **Order**: Sidecar (`.ttml` / `.lrc`) → Embedded (`USLT`/`SYLT`, Vorbis `LYRICS`, MP4 `©lyr`) → Online (`LRCLIB` → `NetEase` → `Kugou`).
- **Validation**: `LyricsTrackMatcher.scoreMatch` normalizes titles/artists, rejects >20 s duration mismatches, and rejects unrelated titles/artists.
- **Resilience**: `LyricsCache` deduplicates concurrent requests per `(songId, query)` key, caches only non-empty results, never overwrites valid cached lyrics with empty/error results, and honours `ref.onDispose` cancellation flags to discard stale responses.

## Audio-Only Media Indexing (`audio_engine.dart`, `media_scanner.dart`, `MediaStoreScanner.kt`, `sayuri_database.dart`)
- **Desktop / Filesystem**: `AudioFormat.isSupportedAudioFile` rejects video extensions and inspects the first 64 bytes to reject disguised video/non-audio containers (EBML/MKV/WebM, AVI, FLV, Ogg Theora, MP4/M4V/MOV, PNG/JPEG/PDF/ZIP) while accepting extensionless audio files with valid audio signatures.
- **Android MediaStore**: `MediaStoreScanner.kt` queries `MediaStore.Audio.Media` with `MIME_TYPE NOT LIKE 'video/%'` and passes `mimeType` to `MediaScanner.ingestMediaStoreEntries`.
- **Database Migration**: `SayuriDatabase` v3 → v4 (`_migrationV4`) deletes legacy video rows from `songs` in place without resetting playlists or play history.

## Folder Browsing & Blacklisting (`settings_page.dart`, `library_providers.dart`, `MainActivity.kt`)
- **Browsing**: `pickFolderDialog` provides in-app directory navigation with permission-denied handling plus a "System picker" action (`MainActivity.pickDirectoryTree` via `ACTION_OPEN_DOCUMENT_TREE` on Android; `FilePicker.pickDirectory` on desktop/iOS).
- **Persistence & Refresh**: `LibraryActions.setFolderBlacklisted` normalizes paths, updates `folder_rules`, removes matching songs from `songs` (never deleting files on disk), and triggers `ScanController.scanAll()` when a folder is removed from the blacklist.

## Android Notification Artwork & Home-Screen Widgets (`MainActivity.kt`, `PlaybackService.kt`, `BaseSayuriWidgetProvider.kt`, `widget_specs.dart`)
- **Notification Artwork**: `MainActivity.pushState` decodes file/`content://`/embedded/folder art up to 512 px, falls back to a branded app-icon bitmap when `showArtwork` is enabled and track art is missing/corrupt, and sets both `METADATA_KEY_ALBUM_ART` and `METADATA_KEY_ART`.
- **Widgets**: `lib/features/settings/data/widget_specs.dart` defines the shared specification for all 7 styles, driving `WidgetsPreviewPage` and matching `android/app/src/main/res/layout/*.xml` and `xml/sayuri_widget*_info.xml`.

## System Media Volume & Mini-Player (`MainActivity.kt`, `player_controller.dart`, `native_media_session.dart`, `sliding_player_overlay.dart`)
- **System Volume**: On Android, `PlayerController.setVolume` drives `AudioManager.STREAM_MUSIC` via `com.sayuri/playback` (`setSystemVolume`), while `MainActivity` broadcasts `android.media.VOLUME_CHANGED_ACTION` updates to `syncSystemVolume` so the slider tracks hardware volume buttons.
- **Mini-Player Layout**: `SlidingPlayerOverlay` constrains `MarqueeText` rows inside `Flexible` with `height: 1.15` so `miniPlayerHeight` never overflows.
