# Parity Report: Sayuri vs Oto Music+

Date: 2026-12-07

## Feature Parity (`parity.py`)
- **Score:** **100.0 / 100** (`32` counted features, `26` of `26` must-haves done, `2` `skip` rows)
- **Skipped on purpose:**
  - Play Billing / donations paywall (Sayuri ships all features free).
  - Proprietary Oto Music artwork/icons/measured EQ/Google Auto allowlist (clean-room Sayuri assets).

## Verification
- `flutter analyze`: 0 issues
- `flutter test`: full unit + widget test suite (including `test/oto_parity_ui_test.dart`)
- `contrast.py replica/design/tokens.json`: 9/9 pairs pass WCAG AA (0 failures)

## Hardware-Only Surfaces (Unverified on Host)
- Android launcher widget pinning (`AppWidgetManager.requestPinAppWidget`) and MediaSession/Auto/Wear/Cast require a physical Android device + receiver.
