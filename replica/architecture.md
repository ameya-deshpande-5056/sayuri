# Architecture: Sayuri (Oto Music+ Clean-Room Parity)

Date: 2026-12-07
Stack: **Flutter 3.x + Riverpod (`flutter_riverpod`) + `go_router` + Drift/SQLite (`sqlite3`) + `media_kit`/libmpv + platform bridges (Android `MethodChannel('com.sayuri/playback')`, iOS/macOS `com.sayuri/now-playing`, Windows SMTC)**.

> **Key Principle:** Sayuri's real audio, persistence, tagging, lyrics, Cast, and native widget backends remain the single source of truth. We do **not** introduce mock data or a second audio/state layer.

## 1. Layering & State Ownership

| Layer | Responsibility | Source of Truth |
| --- | --- | --- |
| **Audio & Playback** | Universal libmpv/FFmpeg decoder (`MediaKitEngine`), system fallback, dual-deck crossfade, ReplayGain, sleep timer, mpv `af` EQ | `PlayerController` (`StateNotifier<PlayerState>`) in `lib/features/player/data/player_controller.dart` |
| **Library & Persistence** | Local SQLite v2 (`songs`, `playlists`, `playlist_songs`, `play_events`, `pinned_items`, `folder_rules`), media scanner, artwork cache | `SayuriDatabase` (`lib/core/database/sayuri_database.dart`) + `library_providers.dart` |
| **Settings & Theme** | Theme mode, AMOLED, `AccentPreset`, `PaletteVariant`, contrast, `nowPlayingTheme`, EQ bands/gains/knobs, sort orders, nav items, home rows | `SettingsController` (`lib/core/settings/settings_controller.dart`) |
| **Navigation & Global Overlay** | Tabbed `LibraryShell` + sub-routes (`go_router`), plus global `Overlay` above `Navigator` for `SlidingPlayerOverlay` | `appRouter` (`lib/core/router/app_router.dart`) + `SayuriApp` (`lib/app.dart`) |
| **Native Bridges** | Android `PlaybackService` (MediaSession/Auto/Wear) + 7 AppWidgets (`requestPinWidget`), iOS/macOS WidgetKit, Windows SMTC | `native_media_session.dart` + `now_playing_widget.dart` |

## 2. Global `SlidingPlayerOverlay` Integration with `go_router` + `LibraryShell`

To achieve 1:1 finger-flow without breaking `go_router` or `LibraryShell`:
1. **`MaterialApp.router` `builder`:** Wraps the router `child` in a `Stack` + `Overlay` (or a `NavigatorObserver` + `Overlay` host) that renders `SlidingPlayerOverlay` above all routes when `playerControllerProvider.select((s) => s.current != null)`.
2. **Route & Modal Depth Tracking:** A `NavigatorObserver` attached to `appRouter` tracks `_routeDepth` (`PageRoute` pushes outside the shell tabs) and `_popupDepth` (`PopupRoute` dialogs/bottom sheets), plus `Scaffold.onDrawerChanged` for drawer state and `MediaQuery.viewInsetsOf(context).bottom > 0` for soft keyboards.
   - When `_routeDepth == 0` (on `LibraryShell`), collapsed `MiniPlayer` sits at `68.0 + safeBottom` (directly above the `NavigationBar`).
   - When `_routeDepth > 0` (pushed detail/settings screens), collapsed `MiniPlayer` drops flush to `safeBottom`.
   - When `_popupDepth > 0`, drawer open, or keyboard visible, collapsed `MiniPlayer` yields (`IgnorePointer` + fade out).
3. **4-Step System Back Precedence:**
   - Step 1: If `SlidingPlayerOverlay` is expanded (`t > 0.5`), collapse it and consume back.
   - Step 2: If drawer, popup, or sub-route is open, let `Navigator`/`go_router` pop it.
   - Step 3: If selection mode is active on `LibraryShell`, clear selection; if not on Home tab (`branch != 0`), switch to Home tab.
   - Step 4: On Home tab, dispose `EngineRegistry` / `PlayerController` cleanly before `SystemNavigator.pop()` (preserving the `media-kit#1477` exit guard).

## 3. Cross-Platform Guardrails

- **Pointer Devices:** `MaterialScrollBehavior` extended with `touch`, `mouse`, `stylus`, and `trackpad` so `SlidingPlayerOverlay`, `OtoFastScroller`, `PageView`, and `RotaryKnob` respond identically on desktop and mobile.
- **Home Screen Widget Previews (`WidgetsPreviewScreen`):**
  - Renders live Flutter previews of all 7 widget styles (`W01`–`W07`) bound to the current playing `Song` (or sample track if idle).
  - Launcher pinning (`isPinSupported` / `requestPinWidget`) is guarded by `Platform.isAndroid` and calls `com.sayuri/playback` → `AppWidgetManager.requestPinAppWidget` on Android API 26+, showing a clear cross-platform notice on Linux/Windows/macOS/iOS.

## 4. Build Order (Vertical Slices)

| Slice | Scope | Screens / Files | Features Closed |
| --- | --- | --- | --- |
| **Slice 1** | Global `SlidingPlayerOverlay` + 3-way gestures + `ClipRect`/`OverflowBox` + route/modal awareness + 4-step back | `S01`, `S15` (`app.dart`, `app_router.dart`, `library_shell.dart`, `sliding_player_overlay.dart`) | 4 `no`/`partial` must-haves |
| **Slice 2** | `NowPlayingScreen` (`PageView`, telemetry, volume, 5-icon bar, tappable title/artist) + `QueueSheet` (`+N` badge, active border) | `S15`, `S16` (`player_sheet.dart`, `queue_sheet.dart`) | 5 `no`/`partial` features |
| **Slice 3** | `OtoFastScroller`, `50 px` Search Pill + `SearchScreen` with filter chips, color-coded Genre cards, multi-select polish | `S01`, `S03`, `S05`, `S06`, `S08`, `S10`, `S14` | 5 `no`/`partial` features |
| **Slice 4** | Equalizer 5-band + capsule thumb + dual-axis `RotaryKnob`, `WidgetsPreviewScreen` + Android `requestPinWidget` | `S18`, `S22` (`equalizer_page.dart`, `widgets_preview_screen.dart`, `MainActivity.kt`) | 3 `no`/`partial` features |
