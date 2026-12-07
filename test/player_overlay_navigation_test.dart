import 'dart:ui' show Size;

import 'package:flutter/material.dart'
    show NavigationBar, PageView, SizedBox, ValueKey, showModalBottomSheet;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/app.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/router/app_router.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/widgets/common.dart' show PlayerSpeedDial;
import 'package:sayuri/features/equalizer/presentation/equalizer_page.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/player/data/queue.dart';
import 'package:sayuri/features/player/presentation/queue_sheet.dart';
import 'package:sayuri/features/player/presentation/sliding_player_overlay.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestPlayerController extends PlayerController {
  _TestPlayerController(super.ref, PlayerState initialState) {
    state = initialState;
  }

  @override
  Future<void> jumpToIndex(int index) async {
    final queue = state.queue.jumpTo(index);
    if (!queue.hasCurrent) return;
    state = state.copyWith(queue: queue, position: Duration.zero);
  }

  @override
  Future<void> skipToPrevious({bool restartIfNearStart = true}) async {
    final prev = state.queue.rewind();
    if (prev == null || !prev.hasCurrent) return;
    state = state.copyWith(queue: prev, position: Duration.zero);
  }
}

const _testSong = Song(
  id: 1,
  path: '/music/test/track.flac',
  title: 'Test Track',
  artist: 'Test Artist',
  album: 'Test Album',
  duration: Duration(minutes: 3, seconds: 30),
);

Future<void> _pumpSayuriApp(
  WidgetTester tester, {
  List<Song> queueSongs = const [_testSong],
  bool seedLibrary = false,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = SayuriDatabase.memory();
  addTearDown(database.close);
  if (seedLibrary) {
    await database.upsertSong(
      const SongDraft(
        path: '/music/test/track.flac',
        title: 'Test Track',
        artist: 'Test Artist',
        album: 'Test Album',
      ),
    );
  }

  final initialPlayerState = PlayerState(
    queue: PlayQueue.start(queueSongs),
    playing: false,
    buffering: false,
    position: const Duration(seconds: 15),
    duration: queueSongs.first.duration,
    source: PlaybackSource.library,
  );

  sayuriRouteObserver.routeDepth.value = 0;
  sayuriRouteObserver.popupDepth.value = 0;
  appRouter.go('/home');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
        playerControllerProvider.overrideWith((ref) {
          final controller = _TestPlayerController(ref, initialPlayerState);
          ref.onDispose(controller.disposeController);
          return controller;
        }),
      ],
      child: const SayuriApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'expanded PlayerSheet opens QueueSheet, SleepTimerSheet, and pushes routes',
      (tester) async {
    tester.view.physicalSize = const Size(500, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSayuriApp(tester);

    // Mini player overlay does not block taps on the underlying app shell.
    await tester.tap(find.text('Songs').last);
    await tester.pumpAndSettle();
    expect(find.text('No songs yet'), findsOneWidget);

    // Expand the player sheet.
    sayuriOverlayKey.currentState!.expand();
    await tester.pumpAndSettle();
    expect(sayuriOverlayKey.currentState!.isExpanded, isTrue);

    // Tapping Lyrics toggles inline lyrics with the Edit / Full button.
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();
    expect(find.text('Edit / Full'), findsOneWidget);
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();

    // Tapping Queue opens QueueSheet above the player without Navigator errors.
    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    expect(find.byType(QueueSheet), findsOneWidget);

    // Close QueueSheet.
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(QueueSheet), findsNothing);

    // Tapping Sleep opens the sleep timer modal sheet.
    await tester.tap(find.byTooltip('Sleep timer'));
    await tester.pumpAndSettle();
    expect(find.text('Sleep timer'), findsOneWidget);

    // Dismiss sleep timer sheet via scrim tap.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Tapping More -> Equalizer collapses the player and navigates to /equalizer.
    await tester.tap(find.byTooltip('More').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Equalizer'));
    await tester.pumpAndSettle();

    expect(sayuriOverlayKey.currentState!.isExpanded, isFalse);
    expect(find.byType(EqualizerPage), findsOneWidget);

    // Unmount ProviderScope so PlayerController cancels its ticker timer.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets(
      'global speed-dial FAB is absent, subpage modals have no bottom gap, and Home exits on single back',
      (tester) async {
    tester.view.physicalSize = const Size(500, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSayuriApp(tester);

    expect(find.byType(PlayerSpeedDial), findsNothing);

    // Navigate to Songs tab, then press back -> returns to Home without exiting.
    await tester.tap(find.text('Songs').last);
    await tester.pumpAndSettle();
    expect(find.text('No songs yet'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Your library is empty'), findsOneWidget);

    // Back on Home exits immediately without a double-back prompt.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Press back again to exit'), findsNothing);

    // Pushing a sub-route and opening a modal clears the bottom miniplayer padding.
    appRouter.push('/album?name=Test%20Album&artist=Test%20Artist');
    await tester.pumpAndSettle();
    expect(sayuriRouteObserver.routeDepth.value, 1);

    final navCtx = appRouter.routerDelegate.navigatorKey.currentContext!;
    showModalBottomSheet<void>(
      context: navCtx,
      builder: (_) => const SizedBox(height: 120),
    );
    await tester.pumpAndSettle();
    expect(sayuriRouteObserver.popupDepth.value, 1);

    // Dismiss modal.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(sayuriRouteObserver.popupDepth.value, 0);

    appRouter.pop();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('scrolling QueueSheet rows does not reorder tracks',
      (tester) async {
    tester.view.physicalSize = const Size(500, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final songs = List.generate(
      20,
      (i) => Song(
        id: i + 1,
        path: '/music/test/track_$i.flac',
        title: 'Track ${i + 1}',
        artist: 'Test Artist',
        album: 'Test Album',
        duration: const Duration(minutes: 3),
      ),
    );
    await _pumpSayuriApp(tester, queueSongs: songs);

    sayuriOverlayKey.currentState!.expand();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Queue'));
    await tester.pumpAndSettle();
    expect(find.byType(QueueSheet), findsOneWidget);

    // Dragging vertically on a row body scrolls instead of reordering.
    await tester.drag(find.text('Track 2'), const Offset(0, -300));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(QueueSheet)),
    );
    final titles =
        container.read(playerControllerProvider).queue.songs.map((s) => s.title);
    expect(titles.take(3), ['Track 1', 'Track 2', 'Track 3']);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('swiping up on miniplayer expands Now Playing even after slight downward jitter',
      (tester) async {
    tester.view.physicalSize = const Size(500, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSayuriApp(tester);
    expect(sayuriOverlayKey.currentState!.isExpanded, isFalse);

    final miniPlayer = find.byKey(const ValueKey('collapsed_mini_player'));
    expect(miniPlayer, findsOneWidget);

    final center = tester.getCenter(miniPlayer);
    final gesture = await tester.startGesture(center);
    // Slight downward jitter before swiping up in realistic touch steps.
    await gesture.moveBy(const Offset(0, 6));
    await tester.pump(const Duration(milliseconds: 16));
    for (var i = 0; i < 8; i++) {
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(sayuriOverlayKey.currentState!.isExpanded, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('Albums grid-size sheet does not overflow on compact viewports',
      (tester) async {
    tester.view.physicalSize = const Size(500, 520);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSayuriApp(tester, seedLibrary: true);

    await tester.tap(find.text('Albums').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Grid size'));
    await tester.pumpAndSettle();
    expect(find.text('Grid size'), findsOneWidget);

    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('artwork pager stays synced to active track after viewing and dismissing lyrics',
      (tester) async {
    final song1 = _testSong;
    const song2 = Song(
      id: 2,
      path: '/music/test/track2.flac',
      title: 'Second Track',
      artist: 'Artist Two',
      album: 'Album Two',
      duration: Duration(minutes: 4),
    );
    const song3 = Song(
      id: 3,
      path: '/music/test/track3.flac',
      title: 'Third Track',
      artist: 'Artist Three',
      album: 'Album Three',
      duration: Duration(minutes: 3),
    );

    await _pumpSayuriApp(tester, queueSongs: [song1, song2, song3]);

    // Expand Now Playing.
    await tester.tap(find.text('Test Track'));
    await tester.pumpAndSettle();
    expect(sayuriOverlayKey.currentState!.isExpanded, isTrue);

    // Go to Next (song2) by swiping left on the artwork PageView.
    await tester.drag(find.byType(PageView), const Offset(-350, 0));
    await tester.pumpAndSettle();
    expect(find.text('Second Track'), findsWidgets);

    // Open lyrics, then dismiss lyrics.
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Lyrics'));
    await tester.pumpAndSettle();

    // Artwork PageView must still be at page 1 (song2), not snapped back to 0.
    final pageView = tester.widget<PageView>(find.byType(PageView));
    expect(pageView.controller?.page?.round(), 1);
    expect(find.text('Second Track'), findsWidgets);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });

  testWidgets('swiping down on miniplayer clips above bottom navigation bar',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _pumpSayuriApp(tester);

    final navRect = tester.getRect(find.byType(NavigationBar));
    final miniFinder = find.byKey(const ValueKey('player_sheet_pos'));
    final initialRect = tester.getRect(miniFinder);
    expect(initialRect.bottom, lessThanOrEqualTo(navRect.top + 0.5));

    final gesture = await tester.startGesture(initialRect.center);
    await gesture.moveBy(const Offset(0, 32));
    await tester.pump();

    final draggedRect = tester.getRect(miniFinder);
    expect(draggedRect.top, greaterThan(initialRect.top));
    expect(draggedRect.bottom, lessThanOrEqualTo(navRect.top + 0.5));

    await gesture.up();
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
