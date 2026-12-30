import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../player/data/player_controller.dart';
import 'library_providers.dart';
import 'macos_bookmarks.dart';

/// Preference key recording when the library was last scanned end to end.
const lastScanPreferenceKey = 'sayuri.lastScan';

/// How long a populated library can go without a rescan before launch triggers
/// one.
const startupScanInterval = Duration(days: 7);

/// Shortest gap between launch scans when the library is still empty, so a
/// restart loop does not rescan a device that genuinely has no music.
const emptyLibraryScanCooldown = Duration(minutes: 1);

/// Whether the launch scan should run.
///
/// Pure, so the three launch cases (empty library, stale scan, fresh scan) are
/// covered by tests instead of only by the app's startup sequence.
bool shouldStartupScan({
  required int songCount,
  required DateTime? lastScanAt,
  required DateTime now,
}) {
  if (lastScanAt == null) return true;
  final age = now.difference(lastScanAt);
  if (age.isNegative) return false;
  if (songCount <= 0) return age >= emptyLibraryScanCooldown;
  return age > startupScanInterval;
}

/// Shortest gap between fast incremental launch scans on a populated library
/// so rapid restarts do not repeat work while new files still appear on launch.
const fastLaunchScanCooldown = Duration(seconds: 15);

/// Whether a fast incremental delta sync should run on launch for an already
/// populated library.
bool shouldFastLaunchSync({
  required int songCount,
  required DateTime? lastScanAt,
  required DateTime now,
}) {
  if (songCount <= 0) return false;
  if (lastScanAt == null) return true;
  final age = now.difference(lastScanAt);
  if (age.isNegative) return false;
  return age >= fastLaunchScanCooldown;
}

/// Scans the library on launch when it is empty or stale (G5), and runs a fast
/// incremental delta sync on launch for populated libraries without touching
/// listening stats.
///
/// Oto's `MusicWorker` syncs on start and on a schedule; Sayuri previously only
/// scanned from Settings, so a fresh install showed an empty library until the
/// user found "Rescan". This provider runs the same [ScanController] the settings
/// screen uses, so progress and the library revision stay consistent.
///
/// The scan itself is skipped under `FLUTTER_TEST` and while a scan is already
/// running, so it never duplicates work or slows the widget tests down.
final startupScanProvider = Provider<void>((ref) {
  if (Platform.environment['FLUTTER_TEST'] == 'true') return;

  final preferences = ref.read(sharedPreferencesProvider);
  final database = ref.read(databaseProvider);
  final controller = ref.read(scanControllerProvider.notifier);

  // Wait for the first frame before touching the disk. A microtask would run
  // in the same event-loop turn as the initial build, so the scan's database
  // queries and tag reads would compete with the first frames; the post-frame
  // callback starts only once the opening screen has been drawn.
  WidgetsBinding.instance.addPostFrameCallback((_) {
    Future<void>(() async {
      try {
        final count = await database.songCount();
        final lastScan = DateTime.tryParse(
          preferences.getString(lastScanPreferenceKey) ?? '',
        );
        final now = DateTime.now();
        if (!shouldStartupScan(
              songCount: count,
              lastScanAt: lastScan,
              now: now,
            ) &&
            !shouldFastLaunchSync(
              songCount: count,
              lastScanAt: lastScan,
              now: now,
            )) {
          return;
        }
        await MacosBookmarks.instance.restoreBookmarks();
        await controller.scanAll();
      } catch (_) {
        // A failed startup scan must never block the app; the user can rescan
        // from Settings once storage is reachable.
      }
    });
  });
});
