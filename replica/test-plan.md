# Test Plan: Sayuri (Oto Music+ Parity)

Date: 2026-12-07

## Automated Verification
1. **Static Analysis:** `flutter analyze` (0 errors, 0 warnings expected).
2. **Existing Suite:** `flutter test` (all 246+ existing unit/widget tests pass without regressions).
3. **New UI & Gesture Tests (`test/oto_parity_ui_test.dart`):**
   - `SlidingPlayerOverlay`: drag up from collapsed MiniPlayer mid-drag without `RenderFlex` overflow, snap open to `PlayerSheet`, tap collapse, drag down to dismiss.
   - `OtoFastScroller`: drag thumb vertically on a long list, verify teardrop letter badge appears and `ScrollController` jumps.
   - `EqualizerPage`: verify 5-band pill selection and dual-axis `_RotaryKnob` drag updates `bassBoost` / `virtualizer`.
   - `SearchPage`: verify category filter chips (`All`, `Songs`, `Albums`, `Artists`) render and filter results.
   - `WidgetsPreviewPage`: verify all 7 widget style previews render cleanly on non-Android desktop without throwing.
4. **Parity Check:** `python3 replica-diff/parity.py replica/features.csv` — verify 100% must-have parity.
