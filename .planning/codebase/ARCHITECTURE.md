<!-- refreshed: 2026-12-10 -->
</External Integrations>
<Architecture>
**Analysis Date:** 2026-12-10

## System Overview

```text
┌────────────────────────────────────────────────────────────────────────────┐
│                        UI & OS Playback Surfaces                           │
├──────────────────────┬───────────────────────────┬─────────────────────────┤
│   Flutter UI Shell   │     Android Surfaces      │  Apple / Windows / Cast │
│ `lib/features/*/     │ `android/.../kotlin/.../` │ `ios/`, `macos/`,       │
│  presentation/`      │ `PlaybackService.kt`,     │ `windows/`,             │
│ `sliding_player_     │ `SayuriWidgetProvider.kt`,│ `lib/features/cast/`    │
│  overlay.dart`       │ `PlaybackBridge.kt`       │                         │
└──────────┬───────────┴─────────────┬─────────────┴────────────┬────────────┘
           │ commands + state        │ MethodChannel            │ MethodChannel / Cast
           ▼                         ▼                          ▼
┌────────────────────────────────────────────────────────────────────────────┐
│                     Single Playback & State Core                           │
│  `PlayerController` (`lib/features/player/data/player_controller.dart`)    │
│  `PlayQueue` (`queue.dart`), `EqualizerFilters` (`equalizer_filters.dart`) │
│  `Crossfade` (`crossfade.dart`), `ReplayGain` (`replay_gain.dart`)         │
└──────────┬────────────────────────────────────────────────────┬────────────┘
           │ AudioEngine interface                              │ SQL / Prefs
           ▼                                                    ▼
┌────────────────────────────────────┐   ┌───────────────────────────────────┐
│        Audio Decoder Engines       │   │        Persistence & Data         │
│  `MediaKitEngine` (libmpv/FFmpeg)  │   │  `SayuriDatabase` (Drift raw SQL) │
│  `SystemAudioEngine` (just_audio)  │   │  `lib/core/database/              │
│  `EngineRegistry` (exit cleanup)   │   │   sayuri_database.dart`           │
└────────────────────────────────────┘   │  `SettingsController` (Prefs)     │
                                         └───────────────────────────────────┘
```

## Component Responsibilities

| Component | Responsibility | File |
|-----------|----------------|------|
| App Bootstrap | Initializes bindings, `imageCache`, `MediaKit`, `SayuriDatabase`, `CrashReporter`, and `ProviderScope` | `lib/main.dart` |
| App Shell & Lifecycle | Mounts `DynamicColorBuilder`, `MaterialApp.router`, background schedulers, `AppLifecycleListener` (`EngineRegistry.disposeAll()`), and `_GlobalPlayerHost` | `lib/app.dart` |
| Router | Defines `StatefulShellRoute.indexedStack` (7 library tabs) and detail/modal `GoRoute`s | `lib/core/router/app_router.dart` |
| Database | Raw-SQL Drift database (`schemaVersion = 3`) with WAL, foreign keys, and in-place migrations | `lib/core/database/sayuri_database.dart` |
| Playback Controller | Single `StateNotifier<PlayerState>` owning queue, active/crossfade engines, DSP, sleep timer, and play events | `lib/features/player/data/player_controller.dart` |
| Universal Audio Engine | `AudioEngine` backed by `media_kit` (`libmpv`/FFmpeg) with `af` filter graph support | `lib/features/player/data/media_kit_engine.dart` |
| Fallback Audio Engine | `AudioEngine` backed by `just_audio` for files `MediaKitEngine` cannot open | `lib/features/player/data/system_audio_engine.dart` |
| Engine Lifecycle Registry | Tracks live `AudioEngine` instances so exit paths dispose libmpv FFI callbacks safely | `lib/features/player/data/engine_registry.dart` |
| Native Media Session | Bridges `PlayerController` to `com.sayuri/playback` (Android) and `com.sayuri/ios-playback` (iOS) | `lib/features/player/data/native_media_session.dart` |
| Now-Playing Snapshot | Throttled snapshot publisher on `com.sayuri/now-playing` for iOS, macOS, and Windows | `lib/features/player/data/now_playing_widget.dart` |
| Library Scanner | Desktop/fallback isolate-pool folder scanner + Android `MediaStoreScanner` fast path | `lib/features/library/data/media_scanner.dart` |
| Android Host & Bridge | `MainActivity` + `PlaybackBridge` + `PlaybackService` (`MediaSessionCompat`, `MediaBrowserServiceCompat`) + 7 home widgets | `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt` |
| Apple Hosts & Widgets | `AppDelegate` (`SayuriMediaSession`, `SayuriNowPlayingWidgetBridge`), macOS `SayuriNowPlayingBridge`, and WidgetKit extensions | `ios/Runner/AppDelegate.swift`, `macos/Runner/NowPlayingBridge.swift` |
| Desktop Hosts | GTK3 Linux runner (`my_application.cc`) and Win32 Windows runner with SMTC (`now_playing.cpp`) | `linux/runner/my_application.cc`, `windows/runner/flutter_window.cpp` |

## Pattern Overview

**Overall:** Feature-first layered Flutter architecture with Riverpod state management and a single-playback-path native bridge.

**Key Characteristics:**
- **One playback path:** Every UI surface and OS integration (Android notification, Android Auto/Wear, iOS/macOS Now Playing, WidgetKit, Windows SMTC, Chromecast) routes commands into `PlayerController` (`lib/features/player/data/player_controller.dart`). Native code never instantiates a second audio decoder.
- **Feature-first isolation:** Domain logic and Riverpod providers live in `lib/features/<feature>/data/`, while `ConsumerWidget` / `ConsumerStatefulWidget` screens live in `lib/features/<feature>/presentation/`.
- **Raw-SQL Drift persistence:** `SayuriDatabase` (`lib/core/database/sayuri_database.dart`) avoids code generation and keeps all tables, indexes, and migrations auditable in one file.
- **Shared-snapshot widget architecture:** Out-of-process surfaces (iOS/macOS WidgetKit extensions and Windows SMTC) receive throttled snapshots over `com.sayuri/now-playing` (`lib/features/player/data/now_playing_widget.dart`) and return `sayuri://` or SMTC commands on the same channel.

## Layers

**Core Layer (`lib/core/`):**
- Purpose: Cross-cutting models, database, settings, routing, theme, responsive breakpoints, crash diagnostics, and shared widgets.
- Location: `lib/core/`
- Contains: `SayuriDatabase`, `Song`/domain models (`lib/core/models/models.dart`), `AppSettings` + `SettingsController`, `appRouter`, `buildSayuriTheme`, `CrashReporter`.
- Depends on: `drift`, `shared_preferences`, `go_router`, `flutter_riverpod`.
- Used by: All `lib/features/` modules and `lib/app.dart`.

**Feature Data Layer (`lib/features/<name>/data/`):**
- Purpose: Pure Dart domain logic, Riverpod providers, audio engines, scanners, tag I/O, lyrics/metadata HTTP clients, backup, and cast server.
- Location: `lib/features/*/data/`
- Contains: `StateNotifier`s (`PlayerController`), providers (`*Provider`), isolates/workers (`media_scanner.dart`), format parsers (`tag_io.dart`, `vorbis_tag_writer.dart`, `mp4_tag_io.dart`, `ape_tag_io.dart`, `lrc.dart`, `ttml.dart`).
- Depends on: `lib/core/`, `media_kit`, `just_audio`, `flutter_chrome_cast`, `http`, `workmanager`.
- Used by: `lib/features/<name>/presentation/` and `lib/app.dart`.

**Feature Presentation Layer (`lib/features/<name>/presentation/`):**
- Purpose: Screens, detail pages, modal sheets, and the persistent `SlidingPlayerOverlay`.
- Location: `lib/features/*/presentation/`
- Contains: `LibraryShell` (`lib/features/shell/presentation/library_shell.dart`), tab pages, `PlayerSheet`, `MiniPlayer`, `ExternalPlayerPage`.
- Depends on: `lib/core/` and `lib/features/*/data/` providers.
- Used by: `lib/core/router/app_router.dart` and `lib/app.dart`.

**Native Platform Layer (`android/`, `ios/`, `macos/`, `windows/`, `linux/`):**
- Purpose: Host window/activity lifecycle, OS media sessions, home/desktop widgets, and platform-specific storage/media permissions.
- Location: `android/app/src/main/kotlin/com/sayuri/sayuri/`, `ios/`, `macos/`, `windows/runner/`, `linux/runner/`.
- Contains: `MethodChannel` handlers, `MediaSessionCompat`/`MediaBrowserServiceCompat`, `AppWidgetProvider`s, WidgetKit `TimelineProvider`s, Win32 SMTC controller.
- Depends on: Platform SDKs (`MediaStore`, `AVFoundation`/`MediaPlayer`/`WidgetKit`, `GTK3`, `Win32`/`SMTC`).
- Used by: Dart bridges (`native_media_session.dart`, `now_playing_widget.dart`, `media_scanner.dart`).

## Data Flow

### Primary Playback & OS Surface Sync Path

1. User taps a track in `SongsPage` (`lib/features/songs/presentation/songs_page.dart`) or sends a native command via `PlaybackBridge.send(...)` (`android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackBridge.kt:25`).
2. `PlayerController.playSong` (`lib/features/player/data/player_controller.dart`) updates `PlayQueue`, lazily acquires `MediaKitEngine` (falling back to `SystemAudioEngine` on open failure), applies ReplayGain + `equalizer_filters.dart` mpv `af` graph, and starts playback.
3. `nativeMediaSessionProvider` (`lib/features/player/data/native_media_session.dart:28`) listens to `playerControllerProvider` and pushes metadata/state to `com.sayuri/playback` (Android) or `com.sayuri/ios-playback` (iOS), while `nowPlayingWidgetProvider` (`lib/features/player/data/now_playing_widget.dart:47`) throttles updates to `com.sayuri/now-playing` (iOS, macOS, Windows).
4. Native surfaces render notifications, lock-screen controls, Android Auto/Wear queues, and widgets, forwarding transport actions back through the same `MethodChannel` to `handleNativePlaybackCommand` (`lib/features/player/data/native_media_session.dart:41`).

### Library Scan & Database Sync Path

1. On app launch, `startupScanProvider` (`lib/features/library/data/startup_scan.dart`) triggers an incremental scan with a 15-second cooldown.
2. On Android, `media_scanner.dart` invokes `scanMediaStore` over `com.sayuri/playback` to `MediaStoreScanner.kt`, which runs an indexed `ContentResolver` query and returns `SongDraft`s for a single SQLite transaction; artwork is resolved lazily via `resolveArtworkAsync`.
3. On desktop/fallback, `media_scanner.dart` walks configured folders using a 2–4 worker isolate pool (`chunkSize = 32`), parses tags (`tag_io.dart`), caches artwork (`<= 640 px`), and probes durations.
4. `SayuriDatabase` (`lib/core/database/sayuri_database.dart`) upserts by unique `songs.file_path`, preserving `play_count`, `last_played`, `is_favorite`, and `play_events`.

**State Management:**
- Riverpod `ProviderScope` at root (`lib/main.dart:91`) with overridden `sharedPreferencesProvider`, `databaseProvider`, `crashReporterProvider`, and `pendingCrashDiagnosticProvider`.
- `PlayerController` is a `StateNotifier<PlayerState>` emitting immutable snapshots; `SettingsController` manages persisted `AppSettings`.

## Key Abstractions

**`AudioEngine`:**
- Purpose: Uniform decoder abstraction decoupling `PlayerController` from `libmpv` and `just_audio`.
- Examples: `lib/features/player/data/audio_engine.dart`, `lib/features/player/data/media_kit_engine.dart`, `lib/features/player/data/system_audio_engine.dart`.
- Pattern: Strategy pattern with lazy instantiation and `EngineRegistry` tracking.

**`SayuriDatabase`:**
- Purpose: Single SQLite store for songs, playlists, play events, pinned items, impressions, folder rules, song rules, and artwork overrides.
- Examples: `lib/core/database/sayuri_database.dart`.
- Pattern: Raw-SQL Drift `GeneratedDatabase` with explicit `_migrations` map (`v1 -> v2 -> v3`).

**Platform Now-Playing Snapshot (`nowPlayingSnapshot`):**
- Purpose: Pure map payload shared across out-of-process WidgetKit extensions and Windows SMTC.
- Examples: `lib/features/player/data/now_playing_widget.dart`, `ios/Shared/NowPlayingSnapshot.swift`, `macos/Shared/NowPlayingSnapshot.swift`.
- Pattern: Producer-throttled snapshot over `MethodChannel` (`com.sayuri/now-playing`).

## Entry Points

**Flutter App Entry:**
- Location: `lib/main.dart` (`main()`) and `lib/app.dart` (`SayuriApp`).
- Triggers: Standard app launch or Android `ExternalPlayerActivity` (`/external` route).
- Responsibilities: Initializes `MediaKit`, `SayuriDatabase`, `CrashReporter`, `ProviderScope`, and mounts `MaterialApp.router` with `_GlobalPlayerHost`.

**Android Main & External Activities:**
- Location: `android/app/src/main/kotlin/com/sayuri/sayuri/MainActivity.kt`, `ExternalPlayerActivity.kt`, `PlaybackService.kt`, `BootReceiver.kt`.
- Triggers: Launcher icon, `ACTION_VIEW` audio intents, media buttons, widget broadcasts, boot completed.
- Responsibilities: Hosts FlutterEngine, forwards intents as GoRouter locations, bridges `com.sayuri/playback` and `com.sayuri/external_player`, and runs foreground `MediaBrowserServiceCompat`.

**Apple & Desktop Hosts:**
- Location: `ios/Runner/AppDelegate.swift`, `macos/Runner/AppDelegate.swift` + `MainFlutterWindow.swift`, `windows/runner/main.cpp` + `flutter_window.cpp`, `linux/runner/main.cc` + `my_application.cc`.
- Triggers: OS app launch and `sayuri://` widget command URLs (iOS/macOS).
- Responsibilities: Creates platform windows, registers plugins, and wires `SayuriMediaSession`, `SayuriNowPlayingWidgetBridge`, `SayuriNowPlayingBridge`, and `NowPlayingController` (SMTC).

## Architectural Constraints

- **Single decoder & lifecycle safety:** `MediaKit.ensureInitialized()` must run before any engine is created (`lib/main.dart:28`). Every `AudioEngine` must register in `EngineRegistry` (`lib/features/player/data/engine_registry.dart`) and dispose before isolate shutdown to prevent `media-kit#1477` (`Callback invoked after it has been deleted`). `MainActivity.finish()` overrides back-swipe with `moveTaskToBack(true)` (`MainActivity.kt:57-61`) for the same reason.
- **Channel contract coupling:** `com.sayuri/playback` (`lib/features/player/data/native_media_session.dart` ↔ `MainActivity.kt`), `com.sayuri/ios-playback` (`native_media_session.dart` ↔ `ios/Runner/AppDelegate.swift`), `com.sayuri/now-playing` (`now_playing_widget.dart` ↔ `ios/Runner/NowPlayingWidgetBridge.swift`, `macos/Runner/NowPlayingBridge.swift`, `windows/runner/now_playing.cpp`), and `com.sayuri/external_player` (`ExternalPlayerActivity.kt`) must remain schema-compatible across Dart and native code.
- **iOS Xcode build phase ordering:** The iOS WidgetKit extension embed phase must stay ahead of Flutter's `Thin Binary` phase in `ios/Runner.xcodeproj/project.pbxproj` to avoid `Cycle inside Runner` errors (enforced by `tool/check_ios_widget_phases.py`).
- **Cross-platform widget parity:** All 7 now-playing widget styles (`android/.../widget/`, `ios/SayuriWidget/`, `macos/SayuriWidget/`) must remain in parity across platforms.
- **No-op DSP on fallback engine:** `SystemAudioEngine.setEqualizer` is a no-op because `just_audio` lacks a cross-platform `af` filter hook; full EQ/bass/virtualizer requires `MediaKitEngine`.

## Anti-Patterns

### Spawning a Second Native Audio Decoder

**What happens:** Instantiating `MediaPlayer`, `AVPlayer`, or `ExoPlayer` inside Kotlin, Swift, or C++ to play audio for notifications, widgets, or external intents.
**Why it's wrong:** Breaks queue state, crossfade, ReplayGain, EQ filter graphs, listening stats, and creates audio-focus conflicts.
**Do this instead:** Forward all transport commands (`play`, `pause`, `next`, `previous`, `seek`, `playId`, `handoff`) through `PlaybackBridge` / `MethodChannel` to `handleNativePlaybackCommand` in `lib/features/player/data/native_media_session.dart`.

### Unregistered `AudioEngine` or Direct `libmpv` Access from UI

**What happens:** Creating a `media_kit` `Player` outside `MediaKitEngine` / `EngineRegistry`, or calling `Player` APIs from presentation widgets.
**Why it's wrong:** Leaks native FFI callbacks on Android/desktop exit (`media-kit#1477`) and bypasses `PlayerController` state synchronization.
**Do this instead:** Route all playback through `PlayerController` (`lib/features/player/data/player_controller.dart`) and register every engine in `EngineRegistry` (`lib/features/player/data/engine_registry.dart`).

### Bypassing `_GlobalPlayerHost` Navigator Isolation

**What happens:** Mounting `SlidingPlayerOverlay` directly inside a route or sharing the root `Navigator` without `OverlayRoute` isolation.
**Why it's wrong:** Either blocks pointer events on the library shell beneath or breaks modal dialogs/sheets opened from `PlayerSheet` and back-navigation precedence.
**Do this instead:** Keep `SlidingPlayerOverlay` inside `_GlobalPlayerHost`'s dedicated `Navigator` + `_PlayerOverlayRoute` (`lib/app.dart:247-269`) and reserve mini-player bottom padding via `sayuriRouteObserver`.

## Error Handling

**Strategy:** Fail-safe degradation with session crash markers and isolated provider failures.

**Patterns:**
- **Global crash diagnostics:** `main.dart:45-77` installs `FlutterError.onError` and `PlatformDispatcher.instance.onError` backed by `CrashReporter` (`lib/core/diagnostics/crash_reporter.dart`), surfacing unclean exits in a dialog on next launch (`lib/app.dart:68-108`).
- **Engine fallback:** `PlayerController` catches `MediaKitEngine` open failures and falls back to `SystemAudioEngine`, surfacing an error string on `PlayerState.error`.
- **Network & channel isolation:** Lyrics/metadata clients (`lyrics_providers.dart`, `metadata_providers.dart`) isolate per-provider timeouts/errors; `nowPlayingWidgetProvider` catches `MissingPluginException` and `PlatformException` so headless tests and missing hosts never crash playback.

## Cross-Cutting Concerns

**Logging:** `CrashReporter` writes crash logs to `<appSupport>/diagnostics` when `settings.crashReporting` is enabled; native bridges use `NSLog` (Apple) or Android/desktop standard logging.
**Validation:** Backup restore validates `backupVersion == 1` JSON payloads (`lib/features/backup/data/backup_service.dart`); database upgrades validate schema versions sequentially (`lib/core/database/sayuri_database.dart`).
**Permissions:** Android storage/audio permissions (`READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE`) are requested post-first-frame on onboarding (`lib/main.dart:81-88`, `lib/features/library/data/permissions.dart`, `MainActivity.kt`) and via `ScopedTagWriter` (`lib/features/tags/data/scoped_tag_writer.dart`) for `RecoverableSecurityException` MediaStore writes.

---

*Architecture analysis: 2026-12-10*
