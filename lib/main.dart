import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:media_kit/media_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/database/sayuri_database.dart';
import 'core/settings/settings_controller.dart';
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
      unawaited(PermissionRuntime.requestStartupPermissions());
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
}
