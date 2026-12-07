import 'dart:async';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/app_theme.dart';
import 'features/backup/data/scheduled_backup.dart';
import 'features/library/data/startup_scan.dart';
import 'features/player/data/engine_registry.dart';
import 'features/player/data/native_media_session.dart';

/// The root widget: dynamic colour, Material You theming and the GoRouter shell.
class SayuriApp extends ConsumerStatefulWidget {
  const SayuriApp({super.key});

  @override
  ConsumerState<SayuriApp> createState() => _SayuriAppState();
}

class _SayuriAppState extends ConsumerState<SayuriApp> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Last chance to close the decoders before the Dart isolate dies.
    //
    // Android destroys the Flutter engine with the activity, which shuts the
    // isolate down; a media_kit player still alive then calls a deleted Dart
    // callback from its mpv thread and the process aborts (media-kit#1477).
    // Android does not reliably deliver this event before the isolate is gone
    // (flutter#151427), so the back press is handled in the shell too; this is
    // a second net, not the primary one.
    _lifecycle = AppLifecycleListener(
      onDetach: () => unawaited(EngineRegistry.disposeAll()),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
