import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/sayuri_database.dart';
import 'core/settings/app_settings.dart';
import 'core/settings/settings_controller.dart';
import 'features/library/data/library_providers.dart';
import 'features/library/data/media_scanner.dart';
import 'features/library/data/permissions.dart';
import 'features/player/data/player_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // libmpv/FFmpeg powers the universal engine on every platform.
  MediaKit.ensureInitialized();

  // Edge-to-edge shell: transparent bars, content behind the system insets.
  if (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
    ));
  }

  final preferences = await SharedPreferences.getInstance();
  final database = await SayuriDatabase.openDefault();

  // First-run: request permissions before the user gets to the library (G2, G4).
  // On Android 13+ this asks for media and notification permissions; on earlier
  // versions only media. The prompt is shown once and persisted.
  if (Platform.isAndroid) {
    final onboarded = preferences.getBool('sayuri.permissions.onboarded') ?? false;
    if (!onboarded) {
      unawaited(PermissionRuntime.requestMedia());
      unawaited(PermissionRuntime.requestNotifications());
      await preferences.setBool('sayuri.permissions.onboarded', true);
    }
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
      ],
      child: const SayuriApp(),
    ),
  );

  // Automatic library scan on first run and on launch when the library is empty
  // or stale (G5). This mirrors Oto's MusicWorker behaviour: the library is
  // populated without the user having to open Settings and press "Rescan".
  unawaited(_maybeScanOnStartup(database, preferences));
}

/// Scans the library on startup when the library is empty or hasn't been scanned
/// recently.
///
/// Guarded by [FLUTTER_TEST] and by the schedule interval so this does not turn
/// into a brute-force rescan on every launch.
///
/// This runs outside the widget tree so it uses the database and MediaScanner
/// directly rather than going through Riverpod providers.
Future<void> _maybeScanOnStartup(
  SayuriDatabase database,
  SharedPreferences preferences,
) async {
  if (Platform.environment['FLUTTER_TEST'] == 'true') return;

  final songCount = await database.songCount();
  if (songCount > 0) {
    // Library already populated; check whether a rescan is due.
    final lastScan = preferences.getString('sayuri.lastScan');
    final lastScanAt = lastScan != null ? DateTime.tryParse(lastScan) : null;
    final now = DateTime.now();
    // Rescan if the last scan was more than 7 days ago, or if it's been less
    // than 1 minute (the user just installed/reset the app).
    final dueForRescan = lastScanAt == null ||
        now.difference(lastScanAt) > const Duration(days: 7) ||
        now.difference(lastScanAt) < const Duration(minutes: 1);
    if (!dueForRescan) return;
  }

  // Trigger a scan in the background. The scan controller handles cancellation
  // and progress; we just kick it off so the library fills before the user
  // browses.
  try {
    // Read persisted settings to get scan folders and exclusions.
    final settingsJson = preferences.getString('sayuri.settings.v1');
    AppSettings settings;
    if (settingsJson != null) {
      try {
        final json = jsonDecode(settingsJson) as Map<String, Object?>;
        settings = AppSettings.fromJson(json);
      } catch (_) {
        settings = AppSettings();
      }
    } else {
      settings = AppSettings();
    }

    final probe = DurationProbe();
    final scanner = MediaScanner(
      database: database,
      probe: probe,
    );
    final roots = settings.scanFolders.isEmpty
        ? await candidateScanFolders()
        : settings.scanFolders;

    // Apply exclusions from settings.
    final excluded = settings.excludedFolders.toSet();
    final allExcluded = await database.blacklistedFolders();
    excluded.addAll(allExcluded);

    // Run the scan asynchronously; don't await so the UI can load.
    unawaited(
      scanner.scan(
        roots,
        excluded: excluded,
        onProgress: (progress) {
          // Progress is ignored at startup; the user sees it in the library
          // screen if they open it during a scan.
        },
      ),
    );

    // Clean up the probe after the scan completes (or fails).
    unawaited(probe.dispose());
    await preferences.setString(
      'sayuri.lastScan',
      DateTime.now().toIso8601String(),
    );
  } catch (error) {
    // Best-effort: if the scan fails (e.g. storage not accessible on first
    // launch before permissions), the user can trigger it manually.
    debugPrint('Startup library scan skipped: $error');
  }
}

