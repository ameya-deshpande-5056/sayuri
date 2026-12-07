# Build Log: Sayuri (Oto Music+ Parity)

Date: 2026-12-07

## Slice 1: Global `SlidingPlayerOverlay` & Shell Integration
- Created `lib/features/player/presentation/sliding_player_overlay.dart`:
  - `SlidingPlayerOverlay` with 3-way finger-flow gestures (drag up >8% or `vy < -200` to expand; drag down >36 px or `vy > 320` on collapsed to dismiss/clearQueue; drag L/R ±52 px or `|vx| > 320` with 0.55x parallax to skip tracks, disabled when `t > 0.05`).
  - `ClipRect` + `OverflowBox` pinned at `62 px` (collapsed) and `screenH` (expanded) so mid-drag frames never trigger `RenderFlex` overflow.
  - `SayuriRouteObserver` tracking `routeDepth`, `popupDepth`, and `isDrawerOpen` + `viewInsets.bottom > 0`.
- Updated `lib/app.dart` (`_SayuriScrollBehavior`, `WidgetsBindingObserver.didPopRoute` 4-step back precedence, global `Overlay` host, sub-route bottom padding).
- Updated `lib/core/router/app_router.dart` (`observers: [sayuriRouteObserver]`).
- Updated `lib/features/shell/presentation/library_shell.dart` (removed docked `MiniPlayer`, added `62 px` bottom clearance when a track is loaded, wired `onDrawerChanged`).

## Slice 2: Now Playing & Queue Parity
- Updated `lib/features/player/data/player_controller.dart` to expose `volume` on `PlayerState`.
- Updated `lib/features/player/presentation/player_sheet.dart`:
  - Top `38 × 4 px` drag handle.
  - Bidirectional `_ArtworkPager` (`PageView.builder`) synced with `state.queue.index` and `AnimatedScale` (`1.0` playing / `0.93` paused).
  - Tappable song title -> `/album` and artist -> `/artist`.
  - Audio telemetry badge (`format • bitrate kbps • sampleRate kHz`) + inline `_VolumeSlider`.
  - 5-icon action bar (Lyrics, Favorite toggle, Sleep Timer with live `mm:ss` countdown, Queue, More sheet).
- Updated `lib/features/player/presentation/queue_sheet.dart` with `+N` relative offset badges and active track `primary` border.

## Slice 3: `OtoFastScroller`, Unified `SearchPage` & Color-Coded Genres
- Created `lib/core/widgets/fast_scroller.dart` (`OtoFastScroller` with 1:1 scrubbing and `56 × 56 px` floating teardrop letter badge) and wired it into `SongsPage`, `AlbumsPage`, and `ArtistsPage`.
- Created `lib/features/search/presentation/search_page.dart` (`/search` route) with live query and category filter chips (`All`, `Songs`, `Albums`, `Artists`).
- Updated `lib/features/shell/presentation/library_shell.dart` with the `50 px` Search Pill Bar (`menu` + `'Search your music'` -> `/search` + `CastButton`).
- Updated `lib/features/genres/presentation/genres_page.dart` to render 2-column color-coded genre cards.

## Slice 4: Equalizer Knobs & Home Screen Widget Previews
- Updated `lib/features/equalizer/data/equalizer.dart` (`EqBandCount.five`) and `lib/features/equalizer/presentation/equalizer_page.dart` (`_CapsuleSliderThumbShape` + dual-axis `_RotaryKnob` for Bass boost & Surround).
- Created `lib/features/settings/presentation/widgets_preview_page.dart` (`/widgets-preview`) showing live previews of all 7 widget styles with platform-guarded Android `requestPinWidget`, linked from `SettingsPage`.
