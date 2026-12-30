# Dependency Migration & Override Tracker

Tracks Sayuri's EOL dependency (`sqlite3_flutter_libs`) and pinned packages /
`dependency_overrides` from `pubspec.yaml`, with the concrete toolchain
prerequisites and verification steps required before lifting each pin.

Last reviewed: **2026-12-30** (`Flutter 3.41.9`, `Dart 3.11.5`,
`AGP 8.11.1`, `Kotlin 2.2.20`, CI macOS runner `macos-15`).

---

## 1. `sqlite3_flutter_libs` (`0.5.24` → EOL `0.6.0+eol`)

- **Current state:** `sqlite3: ^2.4.5` (locked `2.9.4`) +
  `sqlite3_flutter_libs: 0.5.24`. `flutter pub outdated` reports
  `sqlite3_flutter_libs 0.6.0+eol` and `sqlite3 3.9.5` latest.
- **Why pinned:** `sqlite3` `3.x` replaces `sqlite3_flutter_libs` with Dart
  native build hooks (`native_toolchain_c` / `code_assets`), which adds C
  toolchain requirements on desktop builds.
- **Also tied to this migration:** `path_provider_android: '>=2.2.0 <2.3.0'`
  (locked `2.2.23`) and `path_provider_foundation: '>=2.4.0 <2.5.0'` (locked
  `2.4.4`) are pinned for the same native-build-hooks avoidance.
- **Migration plan:**
  1. Wait until all target CI runners (Linux x64/arm64, Windows x64/arm64,
     macOS x64/arm64, Android, iOS) and local dev environments have working
     native-assets builds (and measure RAM/build-time impact on 8 GB hosts).
  2. Remove `sqlite3_flutter_libs`, upgrade `drift` + `sqlite3` to the `3.x`
     native-hooks series, and run `database_migration_test.dart`,
     `database_backup_test.dart`, and full Linux/Android/Windows/macOS builds.
  3. Verify `libsqlite3.so` / `sqlite3.dll` is bundled properly in release
     packages (deb/rpm/Arch/AppImage/Flatpak/Inno Setup).
- **Status:** Tracked — keep pinned until native-assets CI pass is validated.

---

## 2. `permission_handler_android` (`12.0.13` override vs latest `14.2.1`)

- **Current state:** Overridden to `12.0.13` in `pubspec.yaml`.
- **Original reason:** Comment states v14 required a newer Kotlin Gradle plugin
  than the project previously used.
- **Current toolchain check:** `android/settings.gradle.kts` is now on
  **AGP `8.11.1`** and **Kotlin `2.2.20`** (substantially newer than when the
  override was added).
- **Re-evaluation steps:**
  1. On a branch, remove `permission_handler_android: 12.0.13` from
     `dependency_overrides` and run `flutter pub get`.
  2. Run `flutter build apk --debug` and
     `flutter build apk --release --target-platform android-arm64`.
  3. Test first-run `READ_MEDIA_AUDIO` / `POST_NOTIFICATIONS` prompts and
     `isPermanentlyDenied` flow on Android 13+ and Android 9–12 devices.
  4. If green, remove the override and update `AGENTS.md`.
- **Status:** Ready to re-test on a dedicated PR (likely removable now).

---

## 3. `workmanager*` (`0.9.2` / `workmanager_apple 0.9.5` overrides vs latest `0.10.11`)

- **Current state:**
  - `workmanager: 0.9.2`
  - `workmanager_android: 0.9.2` (override, latest `0.10.10`)
  - `workmanager_apple: 0.9.5` (override, latest `0.9.12`)
  - `workmanager_platform_interface: 0.9.3` (override, latest `0.10.5`)
- **Why pinned:** `workmanager_apple 0.9.6+` uses `BGContinuedProcessingTask`
  (iOS 26 SDK / Xcode 26), which fails to compile on `.github/workflows/release.yml`'s
  current `macos-15` (Xcode 16) runners (lines 167, 436, 438).
- **Exit criteria:**
  1. Upgrade the iOS/macOS CI jobs in `.github/workflows/release.yml` to
     `macos-26` (Xcode 26) and confirm all Apple targets build cleanly.
  2. Remove the three `workmanager_*` entries from `dependency_overrides`,
     bump `workmanager` to `^0.10.x`, update `scheduled_backup.dart` for any
     API changes, and verify background backups on Android + iOS hardware.
- **Status:** Blocked on CI upgrading from `macos-15` to `macos-26`.

---

## 4. `dynamic_color` (`1.7.0` vs resolvable `1.9.0` / latest `2.1.0`)

- **Current state:** Direct pin `1.7.0` in `pubspec.yaml`.
- **Original reason:** `1.9.0`'s Android build script used Kotlin DSL syntax the
  older project toolchain rejected.
- **Re-evaluation steps:** Same as `permission_handler_android` — test lifting
  the pin to `^1.9.0` on AGP `8.11.1` / Kotlin `2.2.20` with
  `flutter build apk --debug` and Material You dynamic palette checks on
  Android 12+.
- **Status:** Ready to re-test alongside `permission_handler_android`.
