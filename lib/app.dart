import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/backup/data/scheduled_backup.dart';
import 'features/library/data/startup_scan.dart';
import 'features/player/data/native_media_session.dart';

/// The root widget: dynamic colour, Material You theming and the GoRouter shell.
class SayuriApp extends ConsumerWidget {
  const SayuriApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    // Start/refresh the OS backup schedule for the current interval.
    ref.watch(backupSchedulerProvider);
    // Populate the library on launch when it is empty or stale (G5).
    ref.watch(startupScanProvider);
    // Mirror the player into Android's MediaSession, Android Auto, Wear OS
    // and the home-screen widget.
    ref.watch(nativeMediaSessionProvider);
    return DynamicColorBuilder(
      builder: (light, dark) {
        return MaterialApp.router(
          title: 'Sayuri',
          debugShowCheckedModeBanner: false,
          themeMode: settings.themeMode,
          theme: buildSayuriTheme(
            settings: settings,
            dynamicScheme: settings.dynamicColor ? light : null,
            brightness: Brightness.light,
          ),
          darkTheme: buildSayuriTheme(
            settings: settings,
            dynamicScheme: settings.dynamicColor ? dark : null,
            brightness: Brightness.dark,
          ).copyWith(
            scaffoldBackgroundColor: settings.amoled ? Colors.black : null,
          ),
          routerConfig: appRouter,
        );
      },
    );
  }
}
