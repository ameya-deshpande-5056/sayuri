import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/library/data/startup_scan.dart';
import 'package:sayuri/features/player/data/player_controller.dart';

ScanResult _result() => const ScanResult(
      added: 0,
      updated: 0,
      removed: 0,
      skipped: 0,
      errors: [],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('launch-scan decision', () {
    final now = DateTime(2026, 12, 4, 12);

    test('scans an empty library that was never scanned', () {
      expect(
        shouldStartupScan(songCount: 0, lastScanAt: null, now: now),
        isTrue,
      );
    });

    test('does not rescan an empty library inside the cooldown', () {
      expect(
        shouldStartupScan(
          songCount: 0,
          lastScanAt: now.subtract(const Duration(seconds: 30)),
          now: now,
        ),
        isFalse,
      );
    });

    test('rescans an empty library after the cooldown', () {
      expect(
        shouldStartupScan(
          songCount: 0,
          lastScanAt: now.subtract(const Duration(minutes: 2)),
          now: now,
        ),
        isTrue,
      );
    });

    test('scans a populated library that has no scan timestamp', () {
      expect(
        shouldStartupScan(songCount: 120, lastScanAt: null, now: now),
        isTrue,
      );
    });

    test('does not rescan a fresh populated library', () {
      expect(
        shouldStartupScan(
          songCount: 120,
          lastScanAt: now.subtract(const Duration(days: 1)),
          now: now,
        ),
        isFalse,
      );
    });

    test('rescans a stale populated library', () {
      expect(
        shouldStartupScan(
          songCount: 120,
          lastScanAt: now.subtract(const Duration(days: 8)),
          now: now,
        ),
        isTrue,
      );
    });

    test('treats a clock-skewed future timestamp as fresh', () {
      expect(
        shouldStartupScan(
          songCount: 120,
          lastScanAt: now.add(const Duration(hours: 1)),
          now: now,
        ),
        isFalse,
      );
    });
  });

  group('ScanController records lastScan only after a successful scan', () {
    late SayuriDatabase database;
    late SharedPreferences preferences;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      preferences = await SharedPreferences.getInstance();
      database = SayuriDatabase.memory();
    });

    tearDown(() async {
      await database.close();
    });

    test('records a timestamp, bumps the library revision and reports progress',
        () async {
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
        scanControllerProvider.overrideWith((ref) => ScanController(
              ref,
              scanRunner: ({
                required roots,
                required excluded,
                required excludedSongs,
                onProgress,
              }) async {
                onProgress?.call(
                  const ScanProgress(scanned: 1, total: 2, currentPath: '/a'),
                );
                return _result();
              },
            )),
      ]);
      addTearDown(container.dispose);

      final controller = container.read(scanControllerProvider.notifier);
      await controller.run(['/tmp/music']);

      expect(
        preferences.getString(lastScanPreferenceKey),
        isNotNull,
        reason: 'a completed scan must be recorded so launch does not repeat it',
      );
      expect(container.read(scanControllerProvider).error, isNull);
      expect(container.read(libraryRevisionProvider), 1);
    });

    test('does not record a timestamp when the scan throws', () async {
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
        scanControllerProvider.overrideWith((ref) => ScanController(
              ref,
              scanRunner: ({
                required roots,
                required excluded,
                required excludedSongs,
                onProgress,
              }) async {
                throw const FileSystemExceptionForTest();
              },
            )),
      ]);
      addTearDown(container.dispose);

      final controller = container.read(scanControllerProvider.notifier);
      await controller.run(['/tmp/music']);

      expect(preferences.getString(lastScanPreferenceKey), isNull);
      expect(container.read(scanControllerProvider).error, isNotNull);
      expect(container.read(libraryRevisionProvider), 0);
    });
  });
}

/// A plain exception type so the failure path is unambiguous without importing
/// dart:io filesystem types into the assertions.
class FileSystemExceptionForTest implements Exception {
  const FileSystemExceptionForTest();
  @override
  String toString() => 'scan failed';
}
