# Parity Report: Sayuri vs Oto Music+

Date: 2026-12-07

## Feature Parity (`parity.py`)
- **Score:** **100.0 / 100** (`32` counted features, `26` of `26` must-haves done, `2` `skip` rows)
- **Skipped on purpose:**
  - Play Billing / donations paywall (Sayuri ships all features free).
  - Proprietary Oto Music artwork/icons/measured EQ/Google Auto allowlist (clean-room Sayuri assets).

## Verification
- `flutter analyze`: 0 issues
- `flutter test`: full unit + widget test suite, 349 tests (including `test/oto_parity_ui_test.dart`)
- `docs/OTO_GAP_LIST.md`: 49 of 49 rows closed, 0 partial, 0 open; every row carries an
  APK-referenced citation (Oto class/string ↔ Sayuri file/test) in the audit section
- Hardware boundary: G18/G28/G30/lock-screen are proven by mocked channel/intent-level
  tests up to the OS call; the device-only steps are listed in the same document
- `contrast.py replica/design/tokens.json`: 9/9 pairs pass WCAG AA (0 failures)

## Hardware-Only Surfaces (Unverified on Host)
- Android launcher widget pinning (`AppWidgetManager.requestPinAppWidget`) and MediaSession/Auto/Wear/Cast require a physical Android device + receiver.
