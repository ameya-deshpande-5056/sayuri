import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/app_version.dart';
import 'core/database/sayuri_database.dart';
import 'core/diagnostics/crash_reporter.dart';
import 'core/settings/settings_controller.dart';
import 'features/library/data/permissions.dart';
import 'features/player/data/player_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Keep decoded thumbnail cache bounded for low-end devices while keeping
  // visible list/grid artwork hot.
  PaintingBinding.instance.imageCache.maximumSize = 250;
  PaintingBinding.instance.imageCache.maximumSizeBytes = 64 << 20;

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

  // Crash/diagnostic marker (G48): a leftover marker on the next launch means
  // the previous process never reached a clean exit.
  final support = await getApplicationSupportDirectory();
  final crashReporter = CrashReporter(
    Directory('${support.path}/diagnostics'),
  );
  final hadUncleanExit = await crashReporter.hadUncleanExit();
  final previousReport = await crashReporter.previousCrashReport();
  final appVersion = await loadAppVersion();
  await crashReporter.markSessionStart(appVersion: appVersion);

  // Oto's `crashReporting` preference turns the log store off entirely.
  final reportingEnabled =
      SettingsController.readFrom(preferences).crashReporting;

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    if (!reportingEnabled) return;
    unawaited(crashReporter.recordCrash(
      details.exception,
      details.stack,
      source: 'FLUTTER',
      context: 'FlutterError',
    ));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    if (!reportingEnabled) return false;
    unawaited(crashReporter.recordCrash(
      error,
      stack,
      source: 'PLATFORM',
      thread: 'platform',
      context: 'platform',
    ));
    return false;
  };

  // First-run: request permissions after the first frame so the Android
  // Activity is guaranteed to be attached before permission_handler runs.
  // `onboarded` is persisted by `requestStartupPermissions()` only after the
  // prompts complete, so killing the app mid-dialog does not skip onboarding.
  var shouldRequestPermissions = false;
  if (Platform.isAndroid) {
    final onboarded = preferences.getBool('sayuri.permissions.onboarded') ?? false;
    if (!onboarded) {
      shouldRequestPermissions = true;
    }
  }

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
        crashReporterProvider.overrideWithValue(crashReporter),
        pendingCrashDiagnosticProvider.overrideWithValue(
          hadUncleanExit ? previousReport : null,
        ),
      ],
      child: const SayuriApp(),
    ),
  );

  if (shouldRequestPermissions) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(PermissionRuntime.requestStartupPermissions());
    });
  }
}
