# Working on Sayuri

This file is for any agent or contributor picking up the project. Read
[README.md](README.md) first, then [docs/GOALS.md](docs/GOALS.md),
[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md),
[docs/STATUS.md](docs/STATUS.md) and the gap register
[docs/OTO_GAP_LIST.md](docs/OTO_GAP_LIST.md) for what exists and what is still
open. Every one of its 49 rows is audited against specific Oto classes and
strings; when changing behaviour a row claims, update both its citation and the
audit entry, and re-run the channel/intent-level tests that stand in for the
device-only steps (G18, G28, G30, lock screen). Oto Music 5.1.8 is decompiled at `/home/ameya/oto-music-decompiled` if a
comparison needs checking again.

## Non-negotiables

1. **One playback path.** Every surface (phone, notification, Android Auto,
  Wear, widget, Chromecast) must drive the Flutter `PlayerController`. Never
  start a second decoder in native code; native code forwards commands through
  `PlaybackBridge`.
2. **Clean-room assets.** All icons, presets, filter curves and theme art are
  original. Do not copy Oto Music artwork, code or measured EQ data.
3. **No regressions in the working core.** The universal libmpv engine, true
  dual-deck crossfade, FLAC/Ogg tag writing, EQ filter chain and live lyrics
  clients are implemented and tested. Extend them; do not replace them with a
  shim or a mock.
4. **Honest verification.** Never weaken a test, skip a check or claim a device
  surface works when it was only compiled. Report what was run and what needs
  hardware.
5. **Now-playing surface parity across platforms.** Android, iOS, and macOS
  must ship the same set of seven home-screen/WidgetKit now-playing widget
  styles (same transport controls, cover art, and tap-to-open behaviour), and
  any new widget style added on one of those platforms is added on all three in
  the same change. Desktop platforms without a home-screen widget host expose
  their native OS media surface driving the same `PlayerController`: Windows
  implements System Media Transport Controls (SMTC), and Linux implements an
  MPRIS2 D-Bus service (`org.mpris.MediaPlayer2.sayuri`).

## Commands

```bash
export PATH="$HOME/develop/flutter/bin:$PATH"   # this host
flutter pub get
flutter analyze                                  # 0 errors, 0 warnings expected
flutter test                                     # 434 tests
flutter build linux --debug
flutter build apk --debug
flutter build apk --release --target-platform android-arm64

# Integration tests (Linux desktop, real audio + real network)
timeout 500 flutter test integration_test/playback_test.dart -d linux
timeout 500 flutter test integration_test/crossfade_test.dart -d linux
timeout 500 flutter test integration_test/online_test.dart -d linux
```

The Linux integration tests open a window on `DISPLAY=:0`. There is no Android
device or Chromecast receiver on this host, so those surfaces must be verified
elsewhere.

## Layout

- `lib/core/` — Drift database (`sayuri_database.dart`), `Song`/models,
  `go_router` routes, `AppSettings` + persisted `SettingsController`, theme.
- `lib/features/library/data/media_scanner.dart` — folder scan, tag/artwork
  extraction, duration probing.
- `lib/features/player/data/` — `player_controller.dart` (the single player),
  `queue.dart`, `media_kit_engine.dart` (universal engine),
  `system_audio_engine.dart`, `equalizer_filters.dart` (mpv `af` chain),
  `crossfade.dart`, `replay_gain.dart`, `sleep_timer.dart`,
  `native_media_session.dart` (Flutter↔Android bridge).
- `lib/features/equalizer/data/` — EQ math, presets, AutoEq parser/catalogue.
- `lib/features/tags/data/` — `tag_io.dart`, `vorbis_tag_writer.dart`,
  `metadata_providers.dart`.
- `lib/features/lyrics/data/` — `lrc.dart`, `lyrics_providers.dart`.
- `lib/features/backup/data/` — JSON backup/restore, schedule, WorkManager and
  desktop timer wiring.
- `lib/features/cast/data/` — Chromecast controller and the local range HTTP
  server that feeds the receiver.
- `android/app/src/main/kotlin/com/sayuri/sayuri/` — `PlaybackService`
  (MediaBrowserService/MediaSession), `SayuriWidgetProvider`, `PlaybackBridge`,
  `MainActivity`.
- `tool/render_app_icons.py` — regenerates every platform icon from the master
  (needs Pillow: `python3 -m venv /tmp/iconvenv && /tmp/iconvenv/bin/pip
  install pillow`, then run it with the 2048 px master).
- `store/icon/sayuri-icon-v9.svg` — the icon source of truth.

## Conventions

- Riverpod providers live beside their feature (`*Provider`), UI is
  `ConsumerWidget`; the player is a `StateNotifier`.
- Keep the current file layout and naming; small focused files over large ones.
- Comments explain *why* (a constraint, a platform quirk), not what the line does.
- One player; new audio work goes through `AudioEngine` and `PlayerController`.
- Native code only forwards commands and renders OS surfaces.
- Do not add packages that duplicate an existing role (another audio player,
  another tag library, another router) or that require native build hooks on
  desktop.

## Pinned dependencies and why

- `dynamic_color: 1.7.0` — 1.9.0's Android build script uses a Kotlin DSL the
  project toolchain rejects.
- `sqlite3`, `sqlite3_flutter_libs`, `path_provider_android/foundation` — pinned
  to versions without native build hooks so an 8 GB machine does not need a
  clang/NDK toolchain for desktop builds.
- `permission_handler_android: 12.0.13` (override) — 14.x requires a newer
  Kotlin Gradle plugin than this project uses.
- `media_kit*` — the universal decoder. Do not remove them; the FFmpeg engine
  depends on them.

## Known hazards

- `MediaKit.ensureInitialized()` must run before any engine is created; engines
  are created lazily by `PlayerController`.
- Dispose media_kit players before the Flutter engine dies: a live `Player` when
  Android destroys the engine aborts the process with "Callback invoked after it
  has been deleted" (media-kit#1477). Every engine registers in
  `EngineRegistry`; keep that on new engine creation and exit paths.
- Scheduling (WorkManager/desktop timer) is skipped under `FLUTTER_TEST` and
  guarded by the schedule interval; keep that guard.
- The Android bridge channel is `com.sayuri/playback`; Kotlin and Dart must stay
  in sync (`state`, `library`, `command` methods).
- The cast server serves one file with byte ranges on a random port; stop it when
  the session ends.
- The iOS widget extension is injected at CI time; its embed phase must stay
  ahead of Flutter's "Thin Binary" phase or Xcode 15/16 fails with "Cycle
  inside Runner" (the appex copy writes PlugIns, Thin Binary reads
  `${INFOPLIST_PATH}`, and the plist depends on the appex copy). The ordering is
  the load-bearing invariant: Flutter's own
  `xcode_thin_binary_build_phase_input_paths_migration` re-adds the Info.plist
  input to Thin Binary on every `flutter build ios`, so a clean tree is not
  enough. `tool/check_ios_widget_phases.py ios --fix` is the **single** implementation
  of the phase rules (the Ruby injector `tool/configure_widget_targets.rb` only
  creates the targets and then shells out to it); the release workflow runs it
  before the build and again after `pod install`.
- `flutter_launcher_icons` is kept in sync with the new icon source; the icons
  are generated by `tool/render_app_icons.py`, so do not regenerate them from an
  old PNG.
- Treat file state as the source of truth; the working copy may have no
  committed baseline to diff against.
- The Oto comparison is not a licence to copy: use its behaviour and feature set
  as a target, but write every asset, preset and algorithm yourself.

## Definition of done

- `flutter analyze` — no errors or warnings.
- `flutter test` — all unit/widget tests pass (and new behaviour has a test).
- Relevant integration test passes when the change touches decoding, playback,
  crossfade, tags or online providers.
- Affected platform builds still assemble (`flutter build linux --debug`,
  `flutter build apk --debug`).
- Device-only surfaces are stated honestly as unverified, with what a human should
  check.
