# Feature Parity Register

Tracks Sayuri's feature parity against Oto Music 5.1.8, including the mandatory parity and reliability items from Sections 21–23.

## Lyrics & Online Lookup

| Feature | Status | Implementation | Notes |
| --- | --- | --- | --- |
| Multi-provider lyrics fallback (LRCLIB → NetEase → Kugou) | Implemented | `lib/features/lyrics/data/lyrics_providers.dart` | Automatic fallback on miss, timeout, rate limit, HTTP 5xx, or malformed payload; final error shown only after all providers are exhausted |
| Track-validated lyrics matching | Implemented | `LyricsTrackMatcher` in `lyrics_providers.dart` | Validates title, artist, album, and duration (rejects >20s mismatch or unrelated title/artist) |
| Lyrics caching & stale-request prevention | Implemented | `LyricsCache` + `songLyricsProvider` | In-flight deduplication, cancellation on track change/dispose, valid cache never overwritten by empty/failed responses |
| Synced LRC, enhanced word-level karaoke, TTML, plain text | Implemented | `lrc.dart`, `ttml.dart`, `karaoke.dart` | Normalised into `Lyrics` model |

## Library Indexing & Folder Blacklisting

| Feature | Status | Implementation | Notes |
| --- | --- | --- | --- |
| Audio-only media indexing | Implemented | `AudioFormat.isSupportedAudioFile` (`audio_engine.dart`), `MediaScanner` (`media_scanner.dart`), `MediaStoreScanner.kt` | Excludes `.mp4`, `.mkv`, `.avi`, `.webm`, `.mov`, `.wmv`, `.flv`, `.m4v`, `.3gp`, `.ts`, video MIME types, and video magic bytes; supports extensionless audio via magic-byte sniffing |
| Existing DB video cleanup migration | Implemented | `SayuriDatabase` v3 → v4 (`sayuri_database.dart`) | Removes previously indexed video rows while preserving audio rows, playlists, and play history |
| Folder browsing & folder-level blacklisting | Implemented | `pickFolderDialog` (`settings_page.dart`), `MainActivity.pickDirectoryTree`, `LibraryActions.setFolderBlacklisted` | In-app directory browser + Android SAF `ACTION_OPEN_DOCUMENT_TREE` + desktop `FilePicker.pickDirectory`; persists in `folder_rules` + `AppSettings.excludedFolders`; removes matching songs without deleting files and rescans on removal |

## Android Notification Artwork & Home-Screen Widgets

| Feature | Status | Implementation | Notes |
| --- | --- | --- | --- |
| Android notification & lock-screen artwork | Implemented (compiled into APK; device verification pending) | `MainActivity.kt`, `PlaybackService.kt` | Populates `METADATA_KEY_ALBUM_ART`, `METADATA_KEY_ART`, and `setLargeIcon`; 512 px cap; supports file paths, `content://`, `file://`, embedded `MediaMetadataRetriever`, folder cover fallback, and launcher-icon fallback |
| Seven home-screen widget styles (`card_colored`, `md2`, `md3`, `md4`, `md5`, `text_only`, `text_with_image`) | Implemented (compiled into APK; launcher verification pending) | `lib/features/settings/data/widget_specs.dart`, `widgets_preview_page.dart`, `android/app/src/main/res/layout/*.xml`, `xml/sayuri_widget*_info.xml`, `BaseSayuriWidgetProvider.kt` | Shared `SayuriWidgetSpec` drives all 7 in-app previews to match Android RemoteViews layouts; fixed `md2`/`md3`/`md5` cell sizes & resize modes |

## Playback UI & System Volume Controls

| Feature | Status | Implementation | Notes |
| --- | --- | --- | --- |
| System media volume slider (`STREAM_MUSIC`) | Implemented (compiled into APK; device verification pending) | `MainActivity.kt` (`getSystemVolume`, `setSystemVolume`, `VOLUME_CHANGED_ACTION`), `player_controller.dart`, `native_media_session.dart` | In-app volume slider controls Android's `AudioManager.STREAM_MUSIC` and stays synced with hardware volume buttons while decoder gain remains `1.0` for crossfade/sleep-timer fades |
| Mini-player overflow-free layout | Implemented | `lib/features/player/presentation/sliding_player_overlay.dart` | Centered `Column` with `height: 1.15` and `Flexible` `MarqueeText` rows prevents 2.5 px bottom `RenderFlex` overflow |
