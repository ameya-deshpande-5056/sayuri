</Architecture>
<Codebase Structure>
**Analysis Date:** 2026-12-10

## Directory Layout

```text
sayuri/
├── lib/                                    # Flutter / Dart application source
│   ├── main.dart                           # App entry point, MediaKit/DB/CrashReporter init
│   ├── app.dart                            # SayuriApp root widget, theming, _GlobalPlayerHost
│   ├── core/                               # Cross-cutting infrastructure (DB, router, settings, theme)
│   ├── features/                           # Feature-first modules (data/ + presentation/)
│   └── l10n/                               # ARB localization files & generated delegates
├── android/app/src/main/kotlin/com/sayuri/sayuri/
│   ├── MainActivity.kt                     # Single main Activity + com.sayuri/playback channel
│   ├── ExternalPlayerActivity.kt           # Floating ACTION_VIEW task + com.sayuri/external_player
│   ├── PlaybackService.kt                  # Foreground MediaSessionCompat + MediaBrowserServiceCompat
│   ├── PlaybackBridge.kt                   # Thread-safe bridge between Android surfaces & Flutter
│   ├── MediaStoreScanner.kt                # Indexed ContentResolver scan & async artwork resolver
│   ├── SayuriWidgetProvider.kt             # Default home-screen widget provider
│   ├── BootReceiver.kt                     # Reschedules WorkManager backups on device boot
│   └── widget/                             # 6 additional Material/card/text widget providers
├── ios/                                    # iOS runner, WidgetKit extension & shared snapshot
│   ├── Runner/                             # AppDelegate (MediaSession), NowPlayingWidgetBridge, Info.plist
│   ├── SayuriWidget/                       # WidgetKit extension (SayuriWidget.swift, Bundle)
│   ├── Shared/                             # NowPlayingSnapshot.swift shared with Runner & extension
│   └── RunnerTests/                        # XCTest target
├── macos/                                  # macOS runner, WidgetKit extension & shared snapshot
│   ├── Runner/                             # AppDelegate, MainFlutterWindow, NowPlayingBridge.swift
│   ├── SayuriWidget/                       # macOS WidgetKit extension
│   ├── Shared/                             # NowPlayingSnapshot.swift shared with Runner & extension
│   └── RunnerTests/                        # XCTest target
├── linux/                                  # Linux GTK3 desktop runner & desktop assets
│   ├── runner/                             # main.cc, my_application.cc/.h
│   └── data/                               # sayuri.desktop & hicolor app icons
└── windows/                                # Windows Win32 desktop runner & SMTC bridge
    └── runner/                             # main.cpp, flutter_window.cpp, now_playing.cpp/.h, resources/
```

## Directory Purposes

**`lib/core/`:**
- Purpose: Shared infrastructure used across all features.
- Contains:
  - `database/sayuri_database.dart`: Raw-SQL Drift database (`schemaVersion = 3`), migrations, and queries.
  - `models/models.dart`: Core immutable domain models (`Song`, `Playlist`, `SmartPlaylist`, etc.).
  - `router/app_router.dart`: `GoRouter` configuration (`appRouter`) and `sayuriRouteObserver`.
  - `settings/`: `app_settings.dart`, `settings_controller.dart`, `shortcut_categories.dart`, `sort_options.dart`.
  - `theme/`: `app_theme.dart` (`buildSayuriTheme`), `color_presets.dart`.
  - `diagnostics/crash_reporter.dart`: Session crash marker and diagnostic log store.
  - `layout/breakpoints.dart`, `utils/format.dart`, `app_version.dart`, `widgets/` (`common.dart`, `delimiter_picker.dart`, `fast_scroller.dart`).

**`lib/features/`:**
- Purpose: Feature-first modules split into `data/` (logic, providers, services) and `presentation/` (pages, sheets, widgets).
- Contains:
  - `player/`: `player_controller.dart`, `audio_engine.dart`, `media_kit_engine.dart`, `system_audio_engine.dart`, `engine_registry.dart`, `queue.dart`, `crossfade.dart`, `equalizer_filters.dart`, `replay_gain.dart`, `sleep_timer.dart`, `native_media_session.dart`, `now_playing_widget.dart`, `playback_channel.dart`, plus `presentation/` (`sliding_player_overlay.dart`, `player_sheet.dart`, `mini_player.dart`, `queue_sheet.dart`, `now_playing_themes.dart`, `sleep_timer_dial.dart`, `song_details_sheet.dart`).
  - `library/`: `media_scanner.dart`, `startup_scan.dart`, `library_providers.dart`, `library_filters.dart`, `artwork_cache.dart`, `artwork_override_store.dart`, `permissions.dart`, `song_deletion.dart`, `song_specs.dart`.
  - `tags/`: `tag_io.dart`, `vorbis_tag_writer.dart`, `mp4_tag_io.dart`, `ape_tag_io.dart`, `scoped_tag_writer.dart`, `metadata_providers.dart`, `metadata_backfill.dart`, `artwork_backfill_job.dart`, `presentation/tag_editor_page.dart`.
  - `lyrics/`: `lrc.dart`, `ttml.dart`, `karaoke.dart`, `lyrics_providers.dart`, `presentation/karaoke_line.dart`, `presentation/lyrics_editor_page.dart`.
  - `equalizer/`: `equalizer.dart`, `autoeq.dart`, `presentation/equalizer_page.dart`, `presentation/autoeq_page.dart`.
  - `cast/`: `cast_controller.dart`, `cast_media_server.dart`, `presentation/cast_button.dart`.
  - `backup/`: `backup_service.dart`, `backup_schedule.dart`, `scheduled_backup.dart`, `presentation/backup_page.dart`.
  - `home/`: `recommendations.dart`, `recommendation_jobs.dart`, `presentation/home_page.dart`.
  - `playlists/`: `playlist_import_export.dart`, `mediastore_playlist_import.dart`, `presentation/playlists_page.dart`, `presentation/playlist_detail_page.dart`.
  - `stats/`: `listening_stats.dart`, `presentation/stats_page.dart`.
  - `share/`: `share_service.dart`.
  - `permission/`: `permission_service.dart`.
  - Presentation-only browse/utility features: `shell/` (`library_shell.dart`, `selection.dart`), `songs/`, `albums/`, `artists/`, `genres/`, `folders/`, `search/`, `external/`, `settings/`, `about/`.

**`lib/l10n/`:**
- Purpose: Localization strings and generated Flutter `AppLocalizations` delegates.
- Contains: `app_en.arb`, `app_es.arb`, `app_hi.arb`, `l10n.dart`, and `generated/app_localizations*.dart`.

**`android/app/src/main/kotlin/com/sayuri/sayuri/`:**
- Purpose: Android native host, background media service, MediaStore scanner, and 7 home-screen widget providers.
- Key files: `MainActivity.kt`, `PlaybackService.kt`, `PlaybackBridge.kt`, `MediaStoreScanner.kt`, `ExternalPlayerActivity.kt`, `SayuriWidgetProvider.kt`, `widget/BaseSayuriWidgetProvider.kt`, and 6 style-specific `widget_*_provider.kt` files.

**`ios/` and `macos/`:**
- Purpose: Apple host runners, `MPNowPlayingInfoCenter` / `MPRemoteCommandCenter` bridges, and WidgetKit extensions.
- Key files: `ios/Runner/AppDelegate.swift`, `ios/Runner/NowPlayingWidgetBridge.swift`, `ios/SayuriWidget/SayuriWidget.swift`, `ios/Shared/NowPlayingSnapshot.swift`, `macos/Runner/MainFlutterWindow.swift`, `macos/Runner/NowPlayingBridge.swift`, `macos/SayuriWidget/SayuriWidget.swift`, `macos/Shared/NowPlayingSnapshot.swift`.

**`linux/` and `windows/`:**
- Purpose: Desktop host runners and OS integration.
- Key files: `linux/runner/my_application.cc`, `linux/data/sayuri.desktop`, `windows/runner/flutter_window.cpp`, `windows/runner/now_playing.cpp` (Windows SMTC integration).

## Key File Locations

**Entry Points:**
- `lib/main.dart`: Flutter process entry point.
- `lib/app.dart`: Root widget and global player overlay host.
- `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt`: Android main launcher activity.
- `android/app/src/main/kotlin/com/sayuri/sayuri/ExternalPlayerActivity.kt`: Android external `ACTION_VIEW` popup activity.
- `ios/Runner/AppDelegate.swift`: iOS app delegate and implicit engine plugin/channel registration.
- `macos/Runner/MainFlutterWindow.swift`: macOS window host and `SayuriNowPlayingBridge` setup.
- `linux/runner/my_application.cc`: Linux GTK3 application host.
- `windows/runner/flutter_window.cpp`: Windows Win32 Flutter host and `NowPlayingController` setup.

**Configuration & Routing:**
- `lib/core/router/app_router.dart`: All GoRouter routes and shell branches.
- `lib/core/settings/app_settings.dart`: Typed settings model.
- `lib/core/settings/settings_controller.dart`: `SharedPreferences`-backed settings notifier.

**Core Logic:**
- `lib/core/database/sayuri_database.dart`: SQLite schema, migrations, and queries.
- `lib/features/player/data/player_controller.dart`: Single audio controller.
- `lib/features/library/data/media_scanner.dart`: Library scanning and isolate pool.
- `lib/features/tags/data/tag_io.dart`: Audio tag reading and writing dispatcher.

## Naming Conventions

**Files:**
- Dart files use `snake_case.dart` (e.g., `player_controller.dart`, `album_detail_page.dart`).
- Presentation screens end in `*_page.dart`, modal/bottom sheets in `*_sheet.dart`, and Riverpod provider files in `*_providers.dart` or `<domain>.dart`.
- Android Kotlin classes use `PascalCase.kt` (`PlaybackService.kt`), except the 6 widget style providers in `android/app/src/main/kotlin/com/sayuri/sayuri/widget/` which use `widget_<style>_provider.kt`.
- Swift files use `PascalCase.swift`; C/C++ runner files use `snake_case.cc`/`.cpp`/`.h`.

**Directories:**
- Feature directories use plural or domain nouns in `snake_case` (`lib/features/playlists/`, `lib/features/equalizer/`), each containing `data/` and/or `presentation/`.

## Where to Add New Code

**New Feature:**
- Business logic & Riverpod providers: `lib/features/<feature_name>/data/<feature_name>.dart` (or `<feature_name>_providers.dart`).
- UI screens & widgets: `lib/features/<feature_name>/presentation/<feature_name>_page.dart`.
- Route registration: `lib/core/router/app_router.dart`.

**New Playback / DSP / Engine Capability:**
- Engine contract & implementation: `lib/features/player/data/audio_engine.dart`, `media_kit_engine.dart`, `system_audio_engine.dart`.
- Orchestration: `lib/features/player/data/player_controller.dart`.
- Register any new engine instance in `lib/features/player/data/engine_registry.dart`.

**New Database Table or Column:**
- Schema, migration step (`_migrationV<N>`), and queries: `lib/core/database/sayuri_database.dart`.

**New Native Media / Widget Surface:**
- Dart bridge: `lib/features/player/data/native_media_session.dart` or `now_playing_widget.dart`.
- Android: `android/app/src/main/kotlin/com/sayuri/sayuri/` (must maintain parity across all 7 widget styles in `widget/`).
- iOS/macOS: `ios/SayuriWidget/`, `ios/Shared/`, `macos/SayuriWidget/`, `macos/Shared/`.
- Windows: `windows/runner/now_playing.cpp` / `now_playing.h`.

**Shared UI Widgets / Utilities:**
- Cross-feature widgets: `lib/core/widgets/`.
- Formatting & layout helpers: `lib/core/utils/format.dart`, `lib/core/layout/breakpoints.dart`.

## Special Directories

**`lib/l10n/generated/`:**
- Purpose: Generated Dart localization classes from `lib/l10n/*.arb`.
- Generated: Yes (`flutter gen-l10n`).
- Committed: Yes.

**`ios/Flutter/ephemeral/`, `macos/Flutter/ephemeral/`, `linux/flutter/ephemeral/`, `windows/flutter/ephemeral/`:**
- Purpose: Tool-managed Flutter build symlinks/configs per platform.
- Generated: Yes (`flutter build` / `flutter pub get`).
- Committed: No (gitignored).

---

*Structure analysis: 2026-12-10*
