import 'dart:async';
import 'dart:ui' show AppExitResponse;
import 'dart:ui' show PointerDeviceKind;

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/diagnostics/crash_reporter.dart';
import 'core/router/app_router.dart';
import 'core/settings/settings_controller.dart';
import 'core/theme/app_theme.dart';
import 'l10n/generated/app_localizations.dart';
import 'features/backup/data/scheduled_backup.dart';
import 'features/home/data/recommendation_jobs.dart';
import 'features/library/data/library_providers.dart';
import 'features/library/data/macos_bookmarks.dart';
import 'features/library/data/startup_scan.dart';
import 'features/player/data/engine_registry.dart';
import 'features/player/data/native_media_session.dart';
import 'features/player/data/player_controller.dart';
import 'features/tags/data/artwork_backfill_job.dart';
import 'features/player/presentation/sliding_player_overlay.dart';

/// Enables 1:1 finger-flow gestures across touch, mouse, stylus, and trackpad.
class _SayuriScrollBehavior extends MaterialScrollBehavior {
  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.stylus,
        PointerDeviceKind.trackpad,
      };
}

/// The root widget: dynamic colour, Material You theming, GoRouter shell, and
/// the global [SlidingPlayerOverlay].
class SayuriApp extends ConsumerStatefulWidget {
  const SayuriApp({super.key});

  @override
  ConsumerState<SayuriApp> createState() => _SayuriAppState();
}

class _SayuriAppState extends ConsumerState<SayuriApp>
    with WidgetsBindingObserver {
  late final AppLifecycleListener _lifecycle;
  final GlobalKey<NavigatorState> _playerNavigatorKey =
      GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Last chance to close the decoders before the Dart isolate dies.
    _lifecycle = AppLifecycleListener(
      onDetach: () {
        unawaited(ref.read(crashReporterProvider).markCleanExit());
        // Synchronously disarm libmpv wakeup callbacks before the isolate
        // tears down its FFI callback trampolines (media-kit#1477).
        EngineRegistry.shutdownNow();
      },
      onExitRequested: () async {
        await ref.read(crashReporterProvider).markCleanExit();
        await EngineRegistry.disposeAll();
        return AppExitResponse.exit;
      },
    );
    // Offer the previous run's diagnostic report once the first frame is up
    // (G48), so a crash is visible instead of silent.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_maybeShowCrashReport());
    });
  }

  Future<void> _maybeShowCrashReport() async {
    final cached = ref.read(pendingCrashDiagnosticProvider);
    final reporter = ref.read(crashReporterProvider);
    final report = cached ?? await reporter.previousCrashReport();
    if (report == null) return;
    final context = _playerNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sayuri closed unexpectedly'),
        content: SingleChildScrollView(
          child: SelectableText(
            report.length > 4000
                ? '${report.substring(0, 4000)}\n…'
                : report,
            style: const TextStyle(fontSize: 12),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (dialogContext.mounted) Navigator.pop(dialogContext);
            },
            child: const Text('Copy report'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );
    await reporter.clearReport();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Future<bool> didPopRoute() async {
    final playerNav = _playerNavigatorKey.currentState;
    if (playerNav != null && await playerNav.maybePop()) {
      return true;
    }
    // Step 1 of 4-step back-navigation precedence: collapse expanded player.
    final overlay = sayuriOverlayKey.currentState;
    if (overlay != null && overlay.isExpanded) {
      overlay.collapse();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final isExternalRoute = WidgetsBinding
        .instance.platformDispatcher.defaultRouteName
        .startsWith('/external');

    if (!isExternalRoute) {
      // Start/refresh the OS backup schedule for the current interval.
      ref.watch(backupSchedulerProvider);
      // Run periodic recommendation retention and mode discovery (G22).
      ref.watch(recommendationSchedulerProvider);
      // Populate the library on launch when it is empty or stale (G5).
      ref.watch(startupScanProvider);
      // Persist/revoke macOS security-scoped bookmarks when scanFolders change.
      ref.watch(macosBookmarkSyncProvider);
      // Fill missing album art after a scan when the setting is on (G44).
      ref.watch(artworkBackfillSchedulerProvider);
      // Mirror the player into Android's MediaSession, Android Auto, Wear OS
      // and the home-screen widget.
      ref.watch(nativeMediaSessionProvider);
      // Keep the active queue in sync with tag edits, favourites and deletes.
      ref.listen<int>(libraryRevisionProvider, (_, __) {
        unawaited(
          ref.read(playerControllerProvider.notifier).refreshQueueFromDatabase(),
        );
      });
    }

    return DynamicColorBuilder(
      builder: (light, dark) {
        final lightTheme = buildSayuriTheme(
          settings: settings,
          dynamicScheme: settings.dynamicColor ? light : null,
          brightness: Brightness.light,
        );
        final darkTheme = buildSayuriTheme(
          settings: settings,
          dynamicScheme: settings.dynamicColor ? dark : null,
          brightness: Brightness.dark,
        ).copyWith(
          scaffoldBackgroundColor: settings.amoled ? Colors.black : null,
        );
        return MaterialApp.router(
          title: 'Sayuri',
          debugShowCheckedModeBanner: false,
          // G16: ARB-backed localisation, with a per-app language override.
          locale: settings.localeCode.isEmpty
              ? null
              : Locale(settings.localeCode),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          color: isExternalRoute ? Colors.transparent : null,
          scrollBehavior: _SayuriScrollBehavior(),
          themeMode: settings.themeMode,
          theme: isExternalRoute
              ? lightTheme.copyWith(scaffoldBackgroundColor: Colors.transparent)
              : lightTheme,
          darkTheme: isExternalRoute
              ? darkTheme.copyWith(scaffoldBackgroundColor: Colors.transparent)
              : darkTheme,
          routerConfig: appRouter,
          builder: (context, child) {
            if (isExternalRoute) {
              return child ?? const SizedBox.shrink();
            }
            return _GlobalPlayerHost(
              playerNavigatorKey: _playerNavigatorKey,
              child: child ?? const SizedBox.shrink(),
            );
          },
        );
      },
    );
  }
}

class _GlobalPlayerHost extends ConsumerWidget {
  const _GlobalPlayerHost({
    required this.playerNavigatorKey,
    required this.child,
  });

  final GlobalKey<NavigatorState> playerNavigatorKey;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasSong =
        ref.watch(playerControllerProvider.select((s) => s.current != null));
    final safeBottom = MediaQuery.paddingOf(context).bottom;

    return Focus(
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final focusedWidget = FocusManager.instance.primaryFocus?.context?.widget;
        final inTextInput = focusedWidget is EditableText;
        final key = event.logicalKey;
        final ctrl = HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed;
        final controller = ref.read(playerControllerProvider.notifier);

        if (key == LogicalKeyboardKey.space && !inTextInput && !ctrl) {
          controller.toggle();
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.arrowRight) {
          controller.skipToNext();
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.arrowLeft) {
          controller.skipToPrevious();
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.arrowUp) {
          final next = ref.read(playerControllerProvider).volume + 0.05;
          controller.setVolume(next);
          return KeyEventResult.handled;
        }
        if (ctrl && key == LogicalKeyboardKey.arrowDown) {
          final next = ref.read(playerControllerProvider).volume - 0.05;
          controller.setVolume(next);
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Stack(
        children: [
          ValueListenableBuilder<int>(
            valueListenable: sayuriRouteObserver.routeDepth,
            builder: (context, routeDepth, routeChild) {
              return ValueListenableBuilder<int>(
                valueListenable: sayuriRouteObserver.popupDepth,
                builder: (context, popupDepth, _) {
                  final reserveBottom =
                      hasSong && routeDepth > 0 && popupDepth == 0;
                  if (!reserveBottom) return routeChild!;
                  return Padding(
                    padding: EdgeInsets.only(
                      bottom:
                          SlidingPlayerOverlayState.miniPlayerHeight + safeBottom,
                    ),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: true,
                      child: routeChild!,
                    ),
                  );
                },
              );
            },
            child: child,
          ),
          // Host the sliding player inside its own Navigator with a
          // non-blocking OverlayRoute so modal sheets, dialogs and menus opened
          // from PlayerSheet have a Navigator above the player without
          // intercepting pointer events on the app beneath.
          Navigator(
            key: playerNavigatorKey,
            onGenerateInitialRoutes: (_, __) => [
              _PlayerOverlayRoute(
                builder: (_) => SlidingPlayerOverlay(key: sayuriOverlayKey),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayerOverlayRoute extends OverlayRoute<void> {
  _PlayerOverlayRoute({required this.builder});

  final WidgetBuilder builder;

  @override
  Iterable<OverlayEntry> createOverlayEntries() => [
        OverlayEntry(builder: builder),
      ];
}
