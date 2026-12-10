# Testing Patterns

**Analysis Date:** 2026-12-10

## Test Framework

**Runner:**
- `flutter_test` (SDK) for unit and widget tests under `test/` (69 test files).
- `integration_test` (SDK) for desktop end-to-end audio and network tests under `integration_test/` (3 test files).
- Config: `pubspec.yaml` (`dev_dependencies: flutter_test`, `integration_test`).

**Assertion Library:**
- `package:flutter_test/flutter_test.dart` (`expect`, `findsOneWidget`, `findsWidgets`, `isTrue`, `isFalse`, `isEmpty`, `hasLength`, `contains`, `startsWith`, `greaterThan`).

**Run Commands:**
```bash
flutter analyze                                  # Static analysis (0 errors/warnings expected)
flutter test                                     # Run all unit and widget tests
flutter test test/app_smoke_test.dart            # Run a single test file
timeout 500 flutter test integration_test/playback_test.dart -d linux
timeout 500 flutter test integration_test/crossfade_test.dart -d linux
timeout 500 flutter test integration_test/online_test.dart -d linux
```

## Test File Organization

**Location:**
- Unit and widget tests live in top-level `test/` (mirroring feature/component names rather than deep subdirectories).
- Integration tests live in `integration_test/`.

**Naming:**
- Name every test file `*_test.dart` (`test/queue_test.dart`, `test/database_migration_test.dart`, `test/app_smoke_test.dart`, `integration_test/playback_test.dart`).

**Structure:**
```text
test/
├── audio_only_indexing_test.dart   # Audio-only scanner, magic-byte & DB purge tests
├── app_smoke_test.dart             # Full router + shell + in-memory DB smoke tests
├── database_migration_test.dart    # SQLite v1 -> v4 schema upgrade tests
├── engine_registry_test.dart       # Pure unit tests with lightweight fakes
├── folder_blacklist_browser_test.dart # Folder picker dialog & blacklist/rescan tests
├── lyrics_provider_error_test.dart # Riverpod ProviderContainer + error mapping
├── lyrics_provider_fallback_test.dart # Multi-provider lyrics fallback & cache tests
├── playback_channel_test.dart      # MethodChannel contract tests
├── settings_search_test.dart       # Widget + UncontrolledProviderScope tests
├── widgets_preview_test.dart       # Shared SayuriWidgetSpec 7-style preview tests
├── wikidata_artist_test.dart       # HTTP MockClient tests
└── widget_test.dart                # Isolated component widget tests
integration_test/
├── playback_test.dart              # Real MediaScanner + FfmpegAudioEngine playback
├── crossfade_test.dart             # Dual-deck ffmpeg-generated Ogg crossfade
└── online_test.dart                # Live LRCLIB / iTunes / Deezer / MusicBrainz
```

## Test Structure

**Suite Organization (`test/engine_registry_test.dart`, `test/playback_channel_test.dart`):**
- Use `void main()` with `test(...)` for unit/data tests and `testWidgets(...)` for UI and integration tests.
- Call `TestWidgetsFlutterBinding.ensureInitialized()` at the top of `main()` when testing `MethodChannel` or bindings without `testWidgets`.
- Register cleanup with `addTearDown(...)` immediately after creating temporary directories, databases, `ProviderContainer`s, or stream subscriptions rather than duplicating `try/finally` blocks.

**Example (`test/database_migration_test.dart`):**
```dart
  test('a v1 library upgrades in place and keeps its rows', () async {
    final dir = Directory.systemTemp.createTempSync('sayuri_migration');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File(p.join(dir.path, 'v1.sqlite'));
    _buildV1(file.path);

    final db = SayuriDatabase(NativeDatabase(file));
    addTearDown(db.close);
    ...
  });
```

## Mocking & Fakes

**HTTP Clients (`package:http/testing.dart`):**
- Inject `MockClient` from `package:http/testing.dart` into metadata/lyrics providers (`test/wikidata_artist_test.dart`) to inspect outgoing request URLs/query params and return deterministic JSON or HTTP error codes:
```dart
    final client = MockClient((request) async {
      requested = request.url;
      query = request.url.queryParameters['query'] ?? '';
      return http.Response(jsonEncode({...}), 200);
    });
    final candidates = await WikidataArtistProvider(client).searchByName('Ado');
```

**Riverpod & Persistence Overrides:**
- Override `sharedPreferencesProvider` using `SharedPreferences.setMockInitialValues({})` + `await SharedPreferences.getInstance()`.
- Override `databaseProvider` using `SayuriDatabase.memory()` (plus `addTearDown(database.close)`).
- Use `ProviderContainer(overrides: [...])` for provider-level tests (`test/lyrics_provider_error_test.dart`) and either `ProviderScope(overrides: [...])` or `UncontrolledProviderScope(container: container, ...)` for widget tests (`test/app_smoke_test.dart`, `test/settings_search_test.dart`).

**Platform Channels (`test/playback_channel_test.dart`, `test/scoped_tag_writer_test.dart`):**
- Mock `MethodChannel` calls via `TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, ...)` in `setUp` and clear with `null` in `tearDown`.
- Record `MethodCall` objects into a `List<MethodCall>` to assert both channel method names and argument maps, and throw `PlatformException` to test refusal/error paths.

**Handwritten Fakes over Codegen Mocks:**
- Do not use `mockito` or `build_runner`. Write small, file-private `_Fake*` classes implementing the target interface (`_FakeEngine` in `test/engine_registry_test.dart`, `_FakeLyricsProvider` in `test/lyrics_provider_error_test.dart`), using `noSuchMethod` only when testing a single lifecycle method like `dispose()`.

## Fixtures and Factories

**Database & Domain Fixtures:**
- Construct `Song`, `SongDraft`, and `AppSettings` directly in tests; keep helper builders local to the test file (`_buildV1` in `test/database_migration_test.dart`, `_setupContainer` in `test/lyrics_provider_error_test.dart`, `host(Widget child)` in `test/widget_test.dart`).
- Build binary container fixtures (`makeFakeContainer`, `makeFakeDsf` in `test/ape_dsf_tag_io_test.dart`) or `ffmpeg`-generated audio files in `Directory.systemTemp.createTempSync(...)` (`integration_test/crossfade_test.dart`) rather than committing large binary media fixtures.

## Coverage

**Requirements:**
- No numeric coverage threshold is enforced in CI. `.github/workflows/release.yml` runs `flutter analyze` and `flutter test` on every build.
- Every new behavior or bug fix requires a corresponding unit/widget test (per `AGENTS.md`).

**View Coverage:**
```bash
flutter test --coverage
```

## Test Types

**Unit Tests (`test/`):**
- Cover pure Dart domain logic (`queue_test.dart`, `lrc_test.dart`, `autoeq_test.dart`, `replay_gain_test.dart`), binary tag I/O (`tag_io_test.dart`, `vorbis_tag_writer_test.dart`, `mp4_and_lyrics_test.dart`, `ape_dsf_tag_io_test.dart`), Drift schema & migrations (`database_migration_test.dart`, `database_backup_test.dart`), HTTP clients (`wikidata_artist_test.dart`, `artist_info_test.dart`), and `MethodChannel` contracts (`playback_channel_test.dart`, `scoped_tag_writer_test.dart`).

**Widget Tests (`test/`):**
- Pump individual widgets into a minimal `MaterialApp` (`test/widget_test.dart`) or full pages/router into `ProviderScope` / `UncontrolledProviderScope` (`test/app_smoke_test.dart`, `test/settings_search_test.dart`, `test/song_details_test.dart`).
- Rely on `l10nFor(context)` (`lib/l10n/l10n.dart`) so pages pumped without localization delegates default to English.

**Integration Tests (`integration_test/`):**
- Run on Linux desktop (`-d linux`) with `IntegrationTestWidgetsFlutterBinding.ensureInitialized()` and `MediaKit.ensureInitialized()`.
- Exercise real `libmpv` decoding (`integration_test/playback_test.dart`), dual-deck crossfade with `ffmpeg`-synthesized `.ogg` files (`integration_test/crossfade_test.dart`), and live lyrics/metadata APIs (`integration_test/online_test.dart`).
- Guard host-specific media folders with `skip: !available` (`integration_test/playback_test.dart`) and external API geo/rate-limit conditions with `markTestSkipped(...)` (`integration_test/online_test.dart`).
- Hardware-only surfaces (Android device notifications, Android Auto, Wear, Chromecast receivers, iOS WidgetKit) are not covered by automated tests and must be verified on device.

## Common Patterns

**Async & Stream Testing (`integration_test/playback_test.dart`):**
```dart
final errors = <String>[];
final subscription = engine.errors.listen(errors.add);
addTearDown(subscription.cancel);
await engine.load(path);
await engine.play();
await Future<void>.delayed(const Duration(seconds: 2));
expect(engine.position, greaterThan(Duration.zero));
expect(errors, isEmpty);
```

**Error Testing (`test/lyrics_provider_error_test.dart`, `test/playback_channel_test.dart`):**
- Inject failing `_Fake*` providers or `MockClient` 500 responses or `PlatformException` handlers, then assert the mapped user-facing message or safe fallback value rather than expecting raw exceptions to escape.

---

*Testing analysis: 2026-12-10*
