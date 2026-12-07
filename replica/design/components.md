# Design Components: Sayuri (Oto Music+ Parity)

## 1. `SlidingPlayerOverlay`
- **Variants:** Collapsed (`62 px` height, `2.5 px` bottom progress strip) / Expanded (full viewport).
- **States:** `idle`, `dragging-up`, `dragging-down-dismiss`, `dragging-horizontal`, `obscured-by-modal`.
- **Geometry:** `ClipRect` + `OverflowBox` pinned at `62 px` (collapsed) and `screenH` (expanded) so mid-drag frames never trigger `RenderFlex` overflow.
- **Thresholds:** Expand if `t > 0.08` or `vy < -200`; collapse if `t < 0.82` or `vy > 200`; dismiss if `_dismissDragOffset > 36` or `vy > 320`; skip track if `|dx| > 52` or `|vx| > 320` (horizontal drag disabled when `t > 0.05`).

## 2. `OtoFastScroller`
- **Variants:** Right-edge A–Z scrollbar thumb (`48 px` tall, `22 px` -> `26 px` wide when active) + `56 × 56 px` floating teardrop letter badge (`42 px` left of thumb).
- **States:** `hidden` (short/empty list), `idle`, `dragging`.
- **Motion:** `120 ms` width/color transition; 1:1 `ScrollController.jumpTo` on drag.

## 3. `RotaryKnob` (Equalizer Bass Boost & Surround)
- **Variants:** `112 × 112 px` `CustomPaint` sweeping `270°` from `0.75π`, value readout in `RobotoMono`.
- **States:** `disabled`, `idle`, `dragging` (responds to both `-dy / 140` and `+dx / 140`).

## 4. `SearchPillBar` & `SearchScreen`
- **Variants:** `50 px` tall, `28 px` radius pill in `LibraryShell` header (hamburger menu + `'Search your music'` tap target + `CastButton`).
- **States:** `idle`, `focused`, filtered by `All` / `Songs` / `Albums` / `Artists`.

## 5. `QueueTile` & `GenreCard`
- **QueueTile:** `SongTile` inside `Dismissible(endToStart)` + `ReorderableDragStartListener`, with `+N` `RobotoMono` badge on upcoming artwork and `primary` border on active track.
- **GenreCard:** Color-coded tonal card with genre icon, title, and track count.
