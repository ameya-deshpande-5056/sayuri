</System Prompt>
<Technology Stack>
**Analysis Date:** 2026-12-10

## Languages

**Primary:**
- Dart (`^3.5.0` constraint in `pubspec.yaml`, Dart `3.11.5` in host toolchain) - Application logic, UI, state management, database layer, tag/lyrics parsers, and audio engine bindings in `lib/`

**Secondary:**
- Kotlin (`2.2.20` plugin in `android/settings.gradle.kts`, JVM target `17`) - Android `MediaBrowserService`/`MediaSession` (`android/app/src/main/kotlin/com/sayuri/sayuri/PlaybackService.kt`), `MediaStoreScanner.kt`, `PlaybackBridge.kt`, `MainActivity.kt`, `ExternalPlayerActivity.kt`, `BootReceiver.kt`, `SayuriWidgetProvider.kt`
- Swift - iOS/macOS app delegates, WidgetKit extension (`ios/SayuriWidget/SayuriWidget.swift`, `ios/SayuriWidget/SayuriWidgetBundle.swift`), and now-playing bridges (`ios/Runner/NowPlayingWidgetBridge.swift`, `macos/Runner/NowPlayingBridge.swift`)
- C++ (`cxx_std_14` on Linux in `linux/CMakeLists.txt`, `cxx_std_17` on Windows in `windows/CMakeLists.txt`) - Desktop Flutter runner shells and Windows SMTC/now-playing integration (`windows/runner/now_playing.cpp`)
- Python 3 & Ruby - Build/CI validation and asset tooling (`tool/render_app_icons.py`, `tool/validate_release_surface.py`, `tool/check_ios_widget_phases.py`, `tool/configure_widget_targets.rb`)
- Bash / Shell - Linux packaging scripts (`packaging/appimage/build-appimage.sh`, `packaging/arch/build-pkg.sh`)

## Runtime

**Environment:**
- Flutter `3.41.9` (stable channel, pinned in `.github/workflows/release.yml` and installed on host)
- Android: `minSdk = 28` (Android 9+), `compileSdk` / `targetSdk` via `flutter.compileSdkVersion` / `flutter.targetSdkVersion`, Java 17 (`android/app/build.gradle.kts`), Gradle `8.14` (`android/gradle/wrapper/gradle-wrapper.properties`), Android Gradle Plugin `8.11.1` (`android/settings.gradle.kts`)
- iOS: `platform :ios, '15.0'` (`ios/Podfile`)
- macOS: `platform :osx, '10.15'` (`macos/Podfile`)
- Linux: GTK+ 3.0 (`linux/CMakeLists.txt`)
- Windows: Win32 C++ runner (`windows/CMakeLists.txt`)

**Package Manager:**
- Pub (`flutter pub get`)
- Lockfile: `pubspec.lock` present
- CocoaPods for iOS/macOS native frameworks (`ios/Podfile`, `macos/Podfile`)
- Gradle (`android/gradlew`) for Android dependencies

## Frameworks

**Core:**
- Flutter SDK (`flutter`, `flutter_localizations`) - Cross-platform UI framework with Material Design (`uses-material-design: true`) and ARB localization (`l10n.yaml` -> `lib/l10n/generated/app_localizations.dart`)
- `flutter_riverpod: ^2.6.1` (locked `2.6.1`) - State management (`Provider`, `FutureProvider`, `StateNotifierProvider`)
- `go_router: ^14.6.2` (locked `14.8.1`) - Declarative routing (`lib/core/`)

**Testing:**
- `flutter_test` (SDK) - Unit and widget tests in `test/`
- `integration_test` (SDK) - Real-audio and real-network desktop integration tests in `integration_test/` (`playback_test.dart`, `crossfade_test.dart`, `online_test.dart`)

**Build/Dev:**
- `flutter_lints: ^6.0.0` (locked `6.0.0`, configured in `analysis_options.yaml`) - Static analysis (`flutter analyze`)
- `flutter_launcher_icons: ^0.14.4` (locked `0.14.4`) - Launcher icon generation configured in `pubspec.yaml` alongside `tool/render_app_icons.py` and `store/icon/sayuri-icon-v9.svg`
- CMake (`linux/CMakeLists.txt`, `windows/CMakeLists.txt`), CocoaPods, Gradle `8.14`

## Key Dependencies

**Critical:**
- `media_kit: ^1.2.6` (locked `1.2.6`) + platform audio libs (`media_kit_libs_android_audio: 1.3.8`, `media_kit_libs_linux: 1.2.1`, `media_kit_libs_windows_audio: 1.0.9`, `media_kit_libs_macos_audio: 1.1.4`, `media_kit_libs_ios_audio: 1.1.4`) - Universal libmpv/FFmpeg audio decoder, `af` equalizer filter chain (`lib/features/player/data/equalizer_filters.dart`), and dual-deck crossfade (`lib/features/player/data/media_kit_engine.dart`)
- `just_audio: ^0.9.40` (locked `0.9.46`) - System audio engine option (`lib/features/player/data/system_audio_engine.dart`)
- `drift: ^2.20.0` (locked `2.31.0`) + `sqlite3: ^2.4.5` (locked `2.9.4`) + `sqlite3_flutter_libs: 0.5.24` (pinned without native build hooks) - Raw-SQL SQLite persistence without code generation (`lib/core/database/sayuri_database.dart`, `schemaVersion = 3`)
- `flutter_chrome_cast: ^1.5.0` (locked `1.5.0`) + `cupertino_icons: ^1.0.8` - Chromecast discovery, session control, and media casting (`lib/features/cast/data/cast_controller.dart`)
- `http: ^1.2.2` (locked `1.6.0`) - REST/SPARQL/lyrics HTTP client (`lib/features/tags/data/metadata_providers.dart`, `lib/features/lyrics/data/lyrics_providers.dart`)

**Infrastructure:**
- `shared_preferences: ^2.3.2` (locked `2.5.6`) - Settings and background backup timestamp persistence (`lib/core/settings/settings_controller.dart`, `lib/features/backup/data/scheduled_backup.dart`)
- `path_provider: ^2.1.4` (pinned `path_provider_android: >=2.2.0 <2.3.0`, `path_provider_foundation: >=2.4.0 <2.5.0` to avoid native build hooks) & `path: ^1.9.0` - App support/documents directory resolution
- `permission_handler: ^13.0.2` (overridden `permission_handler_android: 12.0.13` for Kotlin Gradle compatibility) - Runtime storage/audio/notification permissions
- `workmanager: 0.9.2` (pinned with overrides `workmanager_android: 0.9.2`, `workmanager_apple: 0.9.5`, `workmanager_platform_interface: 0.9.3` for Xcode 16 compatibility) - Android/iOS background scheduled backups and recommendation maintenance (`lib/features/backup/data/scheduled_backup.dart`)
- `dynamic_color: 1.7.0` (pinned for Android Gradle compatibility) - Material You dynamic theming
- `image: ^4.8.0` (locked `4.13.1`) - Pure Dart image codec for resizing embedded cover art
- `file_picker: 13.4.1`, `share_plus: ^13.3.1`, `intl: ^0.20.2`, `collection: ^1.18.0`
- AndroidX `androidx.media:media:1.7.0` (`android/app/build.gradle.kts`) - Native `MediaBrowserService` / `MediaSession` support

## Configuration

**Environment:**
- `pubspec.yaml` and `pubspec.lock` manage Dart/Flutter packages and asset declarations (`assets/changelog/CHANGELOG.md`, `pubspec.yaml`, `assets/icons/sayuri.png`)
- `l10n.yaml` configures ARB localization generation from `lib/l10n/app_en.arb` into `lib/l10n/generated/app_localizations.dart`
- `analysis_options.yaml` enables `package:flutter_lints/flutter.yaml`
- `android/gradle.properties` constrains Gradle/Kotlin heaps (`-Xmx1536m`, `-Xmx1024m`, `org.gradle.workers.max=2`) for 8 GB build hosts and disables VFS watching (`org.gradle.vfs.watch=false`)
- `android/local.properties` (untracked/local) supplies `flutter.sdk` to `android/settings.gradle.kts`
- `android/key.properties` (written in CI from secrets) supplies release signing credentials to `android/app/build.gradle.kts`

**Build:**
- `android/app/build.gradle.kts`, `android/build.gradle.kts`, `android/settings.gradle.kts`
- `ios/Podfile`, `macos/Podfile`
- `linux/CMakeLists.txt`, `windows/CMakeLists.txt`
- `packaging/` (`nfpm.yaml`, `appimage/`, `arch/`, `flatpak/`, `windows/`)

## Platform Requirements

**Development:**
- Flutter `3.41.9` / Dart `3.11.5`
- Android: JDK 17, Android SDK (`minSdk 28`), Gradle 8.14
- Linux desktop: `gtk+-3.0`, `pkg-config`, C++14 toolchain, X11/Wayland display (`DISPLAY=:0` for integration tests)
- Windows desktop: Visual Studio C++17 toolchain, Inno Setup (for installer)
- macOS / iOS: Xcode 16 (macOS 15 runner), CocoaPods

**Production:**
- Android 9+ (`minSdk = 28`) — universal and ABI-split APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`)
- iOS 15.0+ — unsigned `.ipa` with `SayuriWidget` WidgetKit extension (`tool/configure_widget_targets.rb`, `tool/check_ios_widget_phases.py`)
- macOS 10.15+ — `.dmg` and `.zip` (`x64` / `arm64`)
- Linux (`x86_64` / `aarch64`) — `.deb`, `.rpm`, `.pkg.tar.zst`, `.AppImage`, `.flatpak`, `.tar.gz`
- Windows (`x64` / `arm64`) — Inno Setup `-setup.exe` and portable `.zip`

---

*Stack analysis: 2026-12-10*
