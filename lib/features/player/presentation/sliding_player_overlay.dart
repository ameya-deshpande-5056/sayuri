import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/common.dart';
import '../data/player_controller.dart';
import 'player_sheet.dart';
import 'queue_sheet.dart';

/// Tracks route depth, modal popup depth, and drawer state so
/// [SlidingPlayerOverlay] sits above the navigation bar on the shell, drops to
/// `safeBottom` on pushed sub-routes, and yields to modals/keyboards.
class SayuriRouteObserver extends NavigatorObserver {
  final ValueNotifier<int> routeDepth = ValueNotifier<int>(0);
  final ValueNotifier<int> popupDepth = ValueNotifier<int>(0);
  final ValueNotifier<bool> isDrawerOpen = ValueNotifier<bool>(false);

  void _schedule(VoidCallback fn) {
    WidgetsBinding.instance.addPostFrameCallback((_) => fn());
  }

  bool _isSubPageRoute(Route<dynamic> route) {
    if (route is! PageRoute<dynamic>) return false;
    // The root StatefulShellRoute sits at the bottom of the navigator stack.
    return !route.isFirst;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute<dynamic>) {
      _schedule(() => popupDepth.value = popupDepth.value + 1);
    } else if (_isSubPageRoute(route)) {
      _schedule(() => routeDepth.value = routeDepth.value + 1);
    }
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute<dynamic>) {
      _schedule(
        () => popupDepth.value = (popupDepth.value - 1).clamp(0, 999),
      );
    } else if (_isSubPageRoute(route)) {
      _schedule(
        () => routeDepth.value = (routeDepth.value - 1).clamp(0, 999),
      );
    }
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is PopupRoute<dynamic>) {
      _schedule(
        () => popupDepth.value = (popupDepth.value - 1).clamp(0, 999),
      );
    } else if (_isSubPageRoute(route)) {
      _schedule(
        () => routeDepth.value = (routeDepth.value - 1).clamp(0, 999),
      );
    }
  }
}

final sayuriRouteObserver = SayuriRouteObserver();
final sayuriOverlayKey = GlobalKey<SlidingPlayerOverlayState>();

/// Global morphing MiniPlayer <-> NowPlaying overlay with 3-way finger-flow
/// gestures (up=expand, down=dismiss, left/right=skip with parallax).
class SlidingPlayerOverlay extends ConsumerStatefulWidget {
  const SlidingPlayerOverlay({super.key});

  @override
  ConsumerState<SlidingPlayerOverlay> createState() =>
      SlidingPlayerOverlayState();
}

class SlidingPlayerOverlayState extends ConsumerState<SlidingPlayerOverlay>
    with SingleTickerProviderStateMixin {
  static const double miniPlayerHeight = 64.0;
  static const double navBarHeight = 68.0;

  late final AnimationController _expandController;
  double _dragStartExpandValue = 0.0;
  bool _isDraggingDownToDismiss = false;
  double _dismissDragOffset = 0.0;
  double _expandedUpDragDistance = 0.0;
  double _horizontalDragOffset = 0.0;

  bool get isExpanded => _expandController.value > 0.5;

  @override
  void initState() {
    super.initState();
    _expandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
  }

  @override
  void dispose() {
    _expandController.dispose();
    super.dispose();
  }

  void expand() {
    _expandController.animateTo(
      1.0,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  void collapse() {
    _expandController.animateTo(
      0.0,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _onVerticalDragStart(DragStartDetails details) {
    _dragStartExpandValue = _expandController.value;
    _isDraggingDownToDismiss = false;
    _expandedUpDragDistance = 0.0;
  }

  void _onVerticalDragUpdate(DragUpdateDetails details, double screenH) {
    final dy = details.delta.dy;
    if (_dragStartExpandValue >= 0.95 && dy < 0 && _expandController.value >= 0.99) {
      _expandedUpDragDistance += -dy;
    }
    if (_expandController.value <= 0.01 &&
        (_isDraggingDownToDismiss || dy > 0)) {
      final nextOffset = _dismissDragOffset + dy;
      if (nextOffset <= 0) {
        // User reversed from a slight downward jitter into an upward swipe:
        // exit dismiss mode and expand smoothly.
        setState(() {
          _isDraggingDownToDismiss = false;
          _dismissDragOffset = 0.0;
        });
      } else {
        setState(() {
          _isDraggingDownToDismiss = true;
          _dismissDragOffset = nextOffset.clamp(0.0, 110.0);
        });
        return;
      }
    }

    final usableHeight = (screenH - miniPlayerHeight).clamp(200.0, 2000.0);
    _expandController.value =
        (_expandController.value - dy / usableHeight).clamp(0.0, 1.0);
  }

  void _onVerticalDragEnd(DragEndDetails details) {
    final vy = details.primaryVelocity ?? 0.0;
    if (_isDraggingDownToDismiss) {
      if (_dismissDragOffset > 36.0 || vy > 320.0) {
        ref.read(playerControllerProvider.notifier).clearQueue();
      }
      setState(() {
        _isDraggingDownToDismiss = false;
        _dismissDragOffset = 0.0;
      });
      return;
    }

    if (_dragStartExpandValue >= 0.95 &&
        _expandController.value >= 0.95 &&
        (vy < -280.0 || _expandedUpDragDistance > 48.0)) {
      _expandedUpDragDistance = 0.0;
      showQueueSheet(context);
      return;
    }

    if (vy < -150.0) {
      expand();
      return;
    }
    if (vy > 200.0) {
      collapse();
      return;
    }

    if (_dragStartExpandValue < 0.5) {
      if (_expandController.value > 0.06) {
        expand();
      } else {
        collapse();
      }
    } else {
      if (_expandController.value < 0.82) {
        collapse();
      } else {
        expand();
      }
    }
  }

  void _onVerticalDragCancel() {
    if (_isDraggingDownToDismiss || _dismissDragOffset != 0.0) {
      setState(() {
        _isDraggingDownToDismiss = false;
        _dismissDragOffset = 0.0;
      });
    }
    if (_expandController.value > 0.0 && _expandController.value < 1.0) {
      if (_expandController.value > 0.5) {
        expand();
      } else {
        collapse();
      }
    }
  }

  void _onHorizontalDragUpdate(DragUpdateDetails details) {
    if (_expandController.value > 0.05) return;
    setState(() {
      _horizontalDragOffset =
          (_horizontalDragOffset + details.delta.dx).clamp(-140.0, 140.0);
    });
  }

  void _onHorizontalDragEnd(DragEndDetails details) {
    if (_expandController.value > 0.05) {
      if (_horizontalDragOffset != 0.0) {
        setState(() => _horizontalDragOffset = 0.0);
      }
      return;
    }
    final vx = details.primaryVelocity ?? 0.0;
    final controller = ref.read(playerControllerProvider.notifier);
    if (_horizontalDragOffset < -52.0 || vx < -320.0) {
      controller.skipToNext();
    } else if (_horizontalDragOffset > 52.0 || vx > 320.0) {
      controller.skipToPrevious(restartIfNearStart: false);
    }
    setState(() => _horizontalDragOffset = 0.0);
  }

  void _onHorizontalDragCancel() {
    if (_horizontalDragOffset != 0.0) {
      setState(() => _horizontalDragOffset = 0.0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerControllerProvider);
    final song = state.current;
    if (song == null) {
      if (_expandController.value > 0) {
        _expandController.value = 0.0;
      }
      return const SizedBox.shrink();
    }

    final media = MediaQuery.of(context);
    final screenH = media.size.height;
    final safeBottom = media.padding.bottom;
    final keyboardOpen = media.viewInsets.bottom > 0;

    return ValueListenableBuilder<int>(
      valueListenable: sayuriRouteObserver.routeDepth,
      builder: (context, routeDepth, _) {
        return ValueListenableBuilder<int>(
          valueListenable: sayuriRouteObserver.popupDepth,
          builder: (context, popupDepth, _) {
            return ValueListenableBuilder<bool>(
              valueListenable: sayuriRouteObserver.isDrawerOpen,
              builder: (context, drawerOpen, _) {
                final obscuredByModal =
                    popupDepth > 0 || drawerOpen || keyboardOpen;

                return AnimatedBuilder(
                  animation: _expandController,
                  builder: (context, _) {
                    final t = _expandController.value;
                    final isOnMainShell = routeDepth == 0;
                    final isTabletOrWide =
                        MediaQuery.sizeOf(context).shortestSide >= 600 ||
                            MediaQuery.sizeOf(context).width >= 720;
                    final collapsedBottom =
                        (isOnMainShell && !isTabletOrWide ? navBarHeight : 0.0) +
                            safeBottom;
                    final collapsedTop =
                        (screenH - collapsedBottom - miniPlayerHeight)
                            .clamp(0.0, screenH);

                    final minBottom = collapsedBottom * (1.0 - t);
                    final maxTop = (screenH - minBottom).clamp(0.0, screenH);
                    final currentTop = (collapsedTop * (1.0 - t) +
                            (_dismissDragOffset * (1.0 - t)))
                        .clamp(0.0, maxTop);
                    final currentBottom = ((collapsedBottom * (1.0 - t)) -
                            (_dismissDragOffset * (1.0 - t)))
                        .clamp(minBottom, screenH);

                    final dismissOpacity = _isDraggingDownToDismiss
                        ? (1.0 - (_dismissDragOffset / 90.0)).clamp(0.2, 1.0)
                        : 1.0;

                    final hiddenCollapsed = t <= 0.01 && obscuredByModal;

                    return Stack(
                      children: [
                        if (t > 0.0)
                          Positioned.fill(
                            key: const ValueKey('player_scrim_pos'),
                            child: IgnorePointer(
                              ignoring: t < 0.05,
                              child: GestureDetector(
                                key: const ValueKey('player_scrim'),
                                onTap: collapse,
                                child: ColoredBox(
                                  color: Colors.black
                                      .withValues(alpha: 0.45 * t),
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          key: const ValueKey('player_sheet_pos'),
                          top: currentTop,
                          left: 0,
                          right: 0,
                          bottom: currentBottom,
                          child: IgnorePointer(
                            ignoring: hiddenCollapsed,
                            child: AnimatedOpacity(
                              duration: const Duration(milliseconds: 140),
                              opacity: hiddenCollapsed ? 0.0 : dismissOpacity,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                dragStartBehavior: DragStartBehavior.down,
                                onVerticalDragStart: _onVerticalDragStart,
                                onVerticalDragUpdate: (d) =>
                                    _onVerticalDragUpdate(d, screenH),
                                onVerticalDragEnd: _onVerticalDragEnd,
                                onVerticalDragCancel: _onVerticalDragCancel,
                                onHorizontalDragUpdate: _onHorizontalDragUpdate,
                                onHorizontalDragEnd: _onHorizontalDragEnd,
                                onHorizontalDragCancel: _onHorizontalDragCancel,
                                child: Material(
                                  color: Colors.transparent,
                                  elevation: t < 0.05 ? 3 : 0,
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      if (t > 0.04)
                                        Opacity(
                                          key: const ValueKey(
                                            'expanded_now_playing',
                                          ),
                                          opacity: Curves.easeInOut.transform(
                                            ((t - 0.12) / 0.68).clamp(0.0, 1.0),
                                          ),
                                          child: ClipRect(
                                            child: OverflowBox(
                                              alignment: Alignment.topCenter,
                                              minHeight: screenH,
                                              maxHeight: screenH,
                                              child: RepaintBoundary(
                                                child: PlayerSheet(
                                                  onCollapse: collapse,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      if (t < 0.35)
                                        IgnorePointer(
                                          ignoring: t > 0.15,
                                          child: Opacity(
                                            key: const ValueKey(
                                              'collapsed_mini_player',
                                            ),
                                            opacity: (1.0 - (t / 0.16))
                                                .clamp(0.0, 1.0),
                                            child: ClipRect(
                                              child: OverflowBox(
                                                alignment: Alignment.topCenter,
                                                minHeight: miniPlayerHeight,
                                                maxHeight: miniPlayerHeight,
                                                child: RepaintBoundary(
                                                  child: _CollapsedMiniPlayer(
                                                    state: state,
                                                    horizontalOffset:
                                                        _horizontalDragOffset,
                                                    onTap: expand,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}

class _CollapsedMiniPlayer extends ConsumerWidget {
  const _CollapsedMiniPlayer({
    required this.state,
    required this.horizontalOffset,
    required this.onTap,
  });

  final PlayerState state;
  final double horizontalOffset;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(playerControllerProvider.notifier);
    final song = state.current!;
    final scheme = Theme.of(context).colorScheme;
    final swipeOpacity =
        (1.0 - horizontalOffset.abs() / 180.0).clamp(0.35, 1.0);

    return Material(
      color: scheme.surfaceContainerHigh,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: SlidingPlayerOverlayState.miniPlayerHeight,
          child: Column(
            children: [
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 2, 8, 2),
                  child: Row(
                    children: [
                      Expanded(
                        child: Transform.translate(
                          offset: Offset(horizontalOffset * 0.55, 0),
                          child: Opacity(
                            opacity: swipeOpacity,
                            child: Row(
                              children: [
                                AlbumArtwork(
                                  path: song.artworkPath,
                                  label: song.displayAlbum,
                                  size: 42.5,
                                  borderRadius: 10,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: MarqueeText(
                                          song.title,
                                          fadeColor:
                                              scheme.surfaceContainerHigh,
                                          style: const TextStyle(
                                            fontSize: 15,
                                            height: 1.15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: MarqueeText(
                                          song.displayArtist,
                                          fadeColor:
                                              scheme.surfaceContainerHigh,
                                          style: TextStyle(
                                            fontSize: 13,
                                            height: 1.15,
                                            fontWeight: FontWeight.w500,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: state.playing ? 'Pause' : 'Play',
                        onPressed: controller.toggle,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(40, 40),
                          padding: const EdgeInsets.all(6),
                        ),
                        icon: state.buffering
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : AnimatedPlayPauseIcon(
                                playing: state.playing,
                                size: 24,
                              ),
                      ),
                      IconButton(
                        tooltip: 'Next',
                        onPressed: controller.skipToNext,
                        style: IconButton.styleFrom(
                          fixedSize: const Size(40, 40),
                          padding: const EdgeInsets.all(6),
                        ),
                        icon: const Icon(Icons.skip_next_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              LinearProgressIndicator(
                value: state.progress,
                minHeight: 1.5,
                backgroundColor: Colors.transparent,
                color: scheme.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
