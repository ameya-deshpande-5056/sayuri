# Coding Conventions

**Analysis Date:** 2026-12-10

## Naming Patterns

**Files:**
- Use `snake_case.dart` for all Dart files across `lib/`, `test/`, and `integration_test/` (e.g., `lib/core/database/sayuri_database.dart`, `lib/features/player/data/player_controller.dart`).
- Name Riverpod provider/controller files by role: `*_controller.dart` (`lib/core/settings/settings_controller.dart`, `lib/features/player/data/player_controller.dart`, `lib/features/cast/data/cast_controller.dart`), `*_providers.dart` (`lib/features/library/data/library_providers.dart`, `lib/features/lyrics/data/lyrics_providers.dart`, `lib/features/tags/data/metadata_providers.dart`), `*_service.dart` (`lib/features/backup/data/backup_service.dart`, `lib/features/share/data/share_service.dart`).
- Name UI screens `*_page.dart` (`lib/features/songs/presentation/songs_page.dart`, `lib/features/settings/presentation/settings_page.dart`) and modal/overlay sheets `*_sheet.dart` (`lib/features/player/presentation/player_sheet.dart`, `lib/features/player/presentation/queue_sheet.dart`).
- Organize features as `lib/features/<feature>/data/` and `lib/features/<feature>/presentation/` with shared primitives in `lib/core/<concern>/`.

**Classes, Enums, and Types:**
- Use `UpperCamelCase` for classes, enums, and typedefs (`SayuriDatabase`, `SettingsController`, `PlayerState`, `SongsSort`).
- Use `lowerCamelCase` for enum values (`CollectionSort.songCount`, `PlaybackEngine.ffmpeg`).
- Prefix file-private classes and helpers with `_` (`_SayuriScrollBehavior`, `_SongsPageState`, `_FakeEngine`).

**Functions, Variables, and Providers:**
- Use `lowerCamelCase` for functions, methods, local variables, and parameters.
- Name Riverpod providers with a `*Provider` suffix (`settingsProvider`, `databaseProvider`, `playerControllerProvider`, `allSongsProvider`, `sortActionsProvider`).
- Prefix private fields and helper functions with `_` (`_prefs`, `_client`, `_settingsKey`, `_read`).
- Keep `k*` or `lowerCamelCase` for constants (`_settingsKey`, `settingsPreferenceKey`).

## Code Style

**Formatting:**
- Standard Dart formatter (`dart format`, 2-space indentation, trailing commas on multi-line argument/parameter lists to preserve vertical formatting).
- Single quotes (`'...'`) for strings throughout `lib/`, `test/`, and `integration_test/`; use double quotes only when a string contains single quotes or in raw SQL literals.

**Linting:**
- Configured via `analysis_options.yaml` including `package:flutter_lints/flutter.yaml` (dev dependency `flutter_lints: ^6.0.0`).
- Zero errors and zero warnings required on `flutter analyze` (enforced in `.github/workflows/release.yml`).
- Avoid `// ignore:` directives in handwritten code; only generated localization files in `lib/l10n/generated/` carry `// ignore_for_file: type=lint` and `// ignore: unused_import`.

## Import Organization

**Order:**
1. `dart:*` standard library imports, alphabetical (e.g., `import 'dart:async';`, `import 'dart:io';`).
2. Blank line, then `package:*` third-party and Flutter/Riverpod imports, alphabetical (e.g., `package:flutter/material.dart`, `package:flutter_riverpod/flutter_riverpod.dart`).
3. Blank line, then relative project imports (`'../../../core/...'`, `'../../...'`, `'...'`), alphabetical.
4. `export '...'` directives placed immediately after imports when re-exporting a companion module.

**Example (`lib/features/lyrics/data/lyrics_providers.dart`):**
```dart
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../tags/data/scoped_tag_writer.dart';
import '../../tags/data/tag_io.dart';
import 'lrc.dart';
import 'ttml.dart';

export 'lrc.dart';
export 'ttml.dart';
```

**Path Aliases:**
- Not used in `lib/`; use relative imports inside `lib/`.
- In `test/` and `integration_test/`, always use `package:sayuri/...` imports.

## State Management & UI Patterns

**Riverpod:**
- Use `Provider<T>` for injected dependencies and derived read-only values; throw `UnimplementedError` for root-injected dependencies overridden in `main()` and tests (`lib/core/settings/settings_controller.dart`, `lib/features/player/data/player_controller.dart`):
```dart
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);
```
- Use `StateNotifier<T>` + `StateNotifierProvider<C, T>` for stateful controllers (`SettingsController` in `lib/core/settings/settings_controller.dart`, `PlayerController` in `lib/features/player/data/player_controller.dart`).
- Use `StateProvider<int>` for revision-bump invalidation signals (`libraryRevisionProvider` in `lib/features/library/data/library_providers.dart`, `playHistoryRevisionProvider` in `lib/features/player/data/player_controller.dart`).
- Encapsulate multi-field mutations in action classes backed by `Ref` (`SortActions` in `lib/features/library/data/library_providers.dart`) rather than exposing raw state setters to UI widgets.

**Widgets:**
- Use `ConsumerWidget` for stateless Riverpod screens/components and `ConsumerStatefulWidget` / `ConsumerState` when owning controllers (`ScrollController`, `TextEditingController`, `AnimationController`), disposing controllers in `dispose()` (`lib/features/songs/presentation/songs_page.dart`).
- Narrow rebuilds with `ref.watch(provider.select((s) => ...))` for high-frequency state such as `playerControllerProvider`.
- Render `AsyncValue<T>` with `.when(loading: ..., error: ..., data: ...)`.
- Look up localized strings with `l10nFor(context)` from `lib/l10n/l10n.dart` instead of `AppLocalizations.of(context)!` so widget tests pumping bare `MaterialApp` instances fall back to English safely.

## Domain Models & Persistence

**Models (`lib/core/models/models.dart`):**
- Keep core domain models (`Song`, `Album`, `Artist`, `Playlist`, etc.) as immutable `const`-constructible plain Dart value objects with `final` fields and no Flutter imports so they run on a plain Dart VM.

**Database (`lib/core/database/sayuri_database.dart`):**
- Declare schema and migrations in raw SQL inside `SayuriDatabase` (no Drift codegen).
- Provide `SayuriDatabase.memory()` alongside `SayuriDatabase.open(path)` and `SayuriDatabase.openDefault()` so tests run against real SQLite in memory.

## Error Handling & Logging

**Error Handling:**
- Wrap global Flutter and isolate errors in `lib/main.dart` (`FlutterError.onError` and `PlatformDispatcher.instance.onError`) and route them to `CrashReporter` (`lib/core/diagnostics/crash_reporter.dart`) when `crashReporting` is enabled.
- In network/IO providers (`lib/features/lyrics/data/lyrics_providers.dart`, `lib/features/tags/data/metadata_providers.dart`), apply explicit `.timeout(...)`, return `null` or empty results on non-200 responses where appropriate, and map low-level exceptions (`HandshakeException`, `SocketException`, `TimeoutException`) to user-facing messages rather than leaking raw stack/TLS strings to the UI.
- In native bridge wrappers (`lib/features/player/data/playback_channel.dart`), catch `PlatformException` and return safe fallback values (`false` / `null`) instead of falling back to unconsented filesystem operations.

**Logging:**
- Avoid `print()` in production code. Use `CrashReporter` (`lib/core/diagnostics/crash_reporter.dart`) for persistent diagnostics and clean-exit markers; never log secrets or user credentials.

## Comments & Documentation

**Docstrings (`///`):**
- Add concise `///` docstrings on public classes, providers, top-level functions, and non-obvious fields.
- Use inline `//` comments to explain *why* (platform constraints, Oto parity context, lifecycle hazards, cache bounds), never *what* the code literally does.

**Example (`lib/main.dart`):**
```dart
  // Keep decoded thumbnail cache bounded for low-end devices while keeping
  // visible list/grid artwork hot.
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;
```

## Module Design

**Exports & Barrel Files:**
- Do not create catch-all barrel files. Only re-export tightly coupled companion modules where callers would otherwise need paired imports (`lib/features/library/data/library_providers.dart` re-exporting `sort_options.dart`, `lib/features/lyrics/data/lyrics_providers.dart` re-exporting `lrc.dart` and `ttml.dart`, `lib/features/player/presentation/player_sheet.dart` re-exporting `now_playing_themes.dart`).

**Single-Path Rules:**
- Route all playback through `AudioEngine` and `PlayerController` (`lib/features/player/data/player_controller.dart`).
- Register every created `AudioEngine` in `EngineRegistry` (`lib/features/player/data/engine_registry.dart`) so `AppLifecycleListener` disposes decoders before isolate teardown.

---

*Convention analysis: 2026-12-10*
