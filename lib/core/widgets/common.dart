import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/models.dart';
import '../utils/format.dart';

/// Album artwork with a deterministic, original fallback tile.
class AlbumArtwork extends StatelessWidget {
  const AlbumArtwork({
    super.key,
    this.path,
    this.size = 56,
    this.borderRadius = 12,
    this.label,
    this.icon = Icons.graphic_eq_rounded,
  });

  final String? path;
  final double size;
  final double borderRadius;
  final String? label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final rawPath = path;
    final hasPath = rawPath != null && rawPath.isNotEmpty;
    final cachePx =
        (size * MediaQuery.devicePixelRatioOf(context)).round().clamp(32, 1024);
    return ClipRRect(
      borderRadius: radius,
      child: SizedBox(
        width: size,
        height: size,
        child: hasPath
            ? Image.file(
                File(rawPath),
                fit: BoxFit.cover,
                cacheWidth: cachePx,
                filterQuality: FilterQuality.low,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => _Fallback(
                  label: label,
                  icon: icon,
                  size: size,
                ),
              )
            : _Fallback(label: label, icon: icon, size: size),
      ),
    );
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({this.label, required this.icon, required this.size});

  final String? label;
  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hash = (label ?? '').codeUnits.fold<int>(7, (a, b) => (a * 31 + b) & 0x7fffffff);
    final start = HSLColor.fromColor(scheme.primaryContainer)
        .withHue(((hash % 360).toDouble() + 0))
        .withSaturation(0.45)
        .withLightness(Theme.of(context).brightness == Brightness.dark ? 0.24 : 0.86)
        .toColor();
    final end = HSLColor.fromColor(start)
        .withHue((((hash % 360) + 40) % 360).toDouble())
        .toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [start, end],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Icon(
          icon,
          size: size * 0.38,
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
        ),
      ),
    );
  }
}

/// A titled section header with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.action});

  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.titleLarge),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: text.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (action != null) action!,
        ],
      ),
    );
  }
}

/// Empty-state placeholder with an icon and one line of copy.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String? message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(compact ? 24 : 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 30, color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
            if (action != null) ...[const SizedBox(height: 18), action!],
          ],
        ),
      ),
    );
  }
}

/// Animates a number from zero to [value] on first build.
class CountUpText extends StatefulWidget {
  const CountUpText({
    super.key,
    required this.value,
    this.suffix = '',
    this.style,
    this.duration = const Duration(milliseconds: 700),
  });

  final int value;
  final String suffix;
  final TextStyle? style;
  final Duration duration;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

class _CountUpTextState extends State<CountUpText>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..forward();

  @override
  void didUpdateWidget(covariant CountUpText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final eased = Curves.easeOutCubic.transform(_controller.value);
        final shown = (widget.value * eased).round();
        return Text(
          '${formatCount(shown)}${widget.suffix}',
          style: widget.style,
        );
      },
    );
  }
}

/// A row of pill-shaped segmented options.
class SegmentedPills<T> extends StatelessWidget {
  const SegmentedPills({
    super.key,
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T value) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final value in values)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                selected: value == selected,
                label: Text(labelBuilder(value)),
                showCheckmark: false,
                selectedColor: scheme.secondaryContainer,
                backgroundColor: scheme.surfaceContainerHigh,
                labelStyle: TextStyle(
                  color: value == selected
                      ? scheme.onSecondaryContainer
                      : scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => onSelected(value),
              ),
            ),
        ],
      ),
    );
  }
}

/// Horizontally scrolling text with a soft edge fade when it overflows.
///
/// Renders a plain [Text] when the content fits within the available width.
/// When it overflows, pauses briefly at the start, then smoothly scrolls
/// horizontally in a continuous loop with edge fading.
class MarqueeText extends StatefulWidget {
  const MarqueeText(
    this.text, {
    super.key,
    this.style,
    this.maxLines = 1,
    this.textAlign = TextAlign.start,
    this.velocity = 32.0,
    this.gap = 48.0,
    this.pauseDuration = const Duration(milliseconds: 1200),
    this.fadeColor,
  });

  final String text;
  final TextStyle? style;
  final int maxLines;
  final TextAlign textAlign;

  /// Scroll speed in logical pixels per second.
  final double velocity;

  /// Horizontal gap between the end of the text and its looped copy.
  final double gap;

  /// Pause at the start before each scroll cycle begins.
  final Duration pauseDuration;

  /// When provided, fades overflowing edges with a gradient overlay instead of
  /// `ShaderMask` (`saveLayer`), avoiding Impeller subpixel top clipping.
  final Color? fadeColor;

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText>
    with SingleTickerProviderStateMixin {
  final ScrollController _scrollController = ScrollController();
  AnimationController? _controller;
  Timer? _pauseTimer;
  double _loopDistance = 0;
  bool _isOverflowing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this)
      ..addListener(_onTick);
    _scheduleMeasure();
  }

  @override
  void didUpdateWidget(covariant MarqueeText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text ||
        oldWidget.style != widget.style ||
        oldWidget.velocity != widget.velocity ||
        oldWidget.gap != widget.gap) {
      _stopAndReset();
      _scheduleMeasure();
    }
  }

  @override
  void dispose() {
    _pauseTimer?.cancel();
    _controller?.removeListener(_onTick);
    _controller?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onTick() {
    if (!_scrollController.hasClients || _loopDistance <= 0) return;
    final maxExtent = _scrollController.position.maxScrollExtent;
    if (maxExtent <= 0) return;
    final target = (_controller!.value * _loopDistance).clamp(0.0, maxExtent);
    _scrollController.jumpTo(target);
  }

  void _stopAndReset() {
    _pauseTimer?.cancel();
    _controller?.stop();
    _controller?.value = 0;
    _loopDistance = 0;
    _isOverflowing = false;
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  void _scheduleMeasure() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final overflows = _scrollController.position.maxScrollExtent > 0.5;
      if (overflows != _isOverflowing) {
        setState(() => _isOverflowing = overflows);
      }
      if (overflows) {
        _startLoop();
      } else {
        _stopAndReset();
      }
    });
  }

  void _startLoop() {
    final controller = _controller;
    if (controller == null || !mounted || !_isOverflowing) return;
    if (MediaQuery.disableAnimationsOf(context)) return;

    final effectiveStyle = DefaultTextStyle.of(context).style.merge(widget.style);
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: effectiveStyle),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();

    _loopDistance = painter.width + widget.gap;
    final durationMs = ((_loopDistance / widget.velocity) * 1000).round().clamp(
          500,
          60000,
        );
    controller.duration = Duration(milliseconds: durationMs);
    _pauseTimer?.cancel();
    _pauseTimer = Timer(widget.pauseDuration, () {
      if (!mounted || !_isOverflowing) return;
      controller.forward(from: 0).whenComplete(() {
        if (mounted && _isOverflowing) {
          controller.value = 0;
          if (_scrollController.hasClients) {
            _scrollController.jumpTo(0);
          }
          _startLoop();
        }
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final effectiveStyle = DefaultTextStyle.of(context).style.merge(widget.style);
    final disableAnimations = MediaQuery.disableAnimationsOf(context);

    if (disableAnimations) {
      return Text(
        widget.text,
        maxLines: widget.maxLines,
        textAlign: widget.textAlign,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    }

    final scroller = Align(
      alignment: widget.textAlign == TextAlign.center
          ? Alignment.center
          : AlignmentDirectional.centerStart,
      widthFactor: 1.0,
      child: SingleChildScrollView(
        controller: _scrollController,
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        // Vertical pad prevents Clip.hardEdge / ShaderMask from shaving tall ascenders.
        padding: const EdgeInsets.symmetric(vertical: 3.0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.text,
              maxLines: 1,
              softWrap: false,
              style: effectiveStyle,
            ),
            if (_isOverflowing) ...[
              SizedBox(width: widget.gap),
              Text(
                widget.text,
                maxLines: 1,
                softWrap: false,
                style: effectiveStyle,
              ),
            ],
          ],
        ),
      ),
    );

    if (!_isOverflowing) {
      return scroller;
    }

    final fadeColor = widget.fadeColor;
    if (fadeColor != null) {
      return Stack(
        alignment: Alignment.centerLeft,
        children: [
          scroller,
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: 8,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [fadeColor, fadeColor.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [fadeColor.withValues(alpha: 0), fadeColor],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    }

    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (bounds) => const LinearGradient(
        colors: [
          Colors.transparent,
          Colors.white,
          Colors.white,
          Colors.transparent,
        ],
        stops: [0.0, 0.03, 0.94, 1.0],
      ).createShader(bounds),
      // Extra vertical margin ensures ShaderMask's saveLayer never clips ascenders.
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: scroller,
      ),
    );
  }
}

/// A song row used by every list in the library.
class SongTile extends StatelessWidget {
  const SongTile({
    super.key,
    required this.song,
    this.index,
    this.onTap,
    this.onLongPress,
    this.trailing,
    this.selected = false,
    this.selectionMode = false,
    this.playing = false,
    this.showArtwork = true,
    this.showAlbum = true,
  });

  final Song song;
  final int? index;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget? trailing;
  final bool selected;
  final bool selectionMode;
  final bool playing;
  final bool showArtwork;
  final bool showAlbum;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final subtitle = [
      song.displayArtist,
      if (showAlbum) song.displayAlbum,
    ].join(' · ');
    return RepaintBoundary(
      child: Container(
        color: selected ? scheme.secondaryContainer.withValues(alpha: 0.6) : null,
        child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        leading: selectionMode
            ? Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              )
            : showArtwork
                ? Stack(
                    children: [
                      AlbumArtwork(
                        path: song.artworkPath,
                        label: song.displayAlbum,
                        size: 46,
                        borderRadius: 12,
                      ),
                      if (playing)
                        Positioned.fill(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.graphic_eq_rounded,
                              color: scheme.primary,
                              size: 22,
                            ),
                          ),
                        ),
                    ],
                  )
                : SizedBox(
                    width: 28,
                    child: playing
                        ? Icon(
                            Icons.graphic_eq_rounded,
                            color: scheme.primary,
                            size: 18,
                          )
                        : Text(
                            index == null ? '' : '${index! + 1}',
                            textAlign: TextAlign.end,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                  ),
        title: Text(
          song.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: playing ? scheme.primary : null,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        trailing: trailing ??
            Text(
              formatDuration(song.duration),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
      ),
      ),
    );
  }
}

/// The floating speed-dial play/shuffle button.
class PlayerSpeedDial extends StatelessWidget {
  const PlayerSpeedDial({
    super.key,
    required this.onPlay,
    required this.onShuffle,
  });

  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return _SpeedDialBody(onPlay: onPlay, onShuffle: onShuffle);
  }
}

class _SpeedDialBody extends StatefulWidget {
  const _SpeedDialBody({required this.onPlay, required this.onShuffle});

  final VoidCallback onPlay;
  final VoidCallback onShuffle;

  @override
  State<_SpeedDialBody> createState() => _SpeedDialBodyState();
}

class _SpeedDialBodyState extends State<_SpeedDialBody>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  );
  late final Animation<double> _animation =
      CurvedAnimation(parent: _controller, curve: Curves.easeOutBack);
  bool _open = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    if (_open) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        IgnorePointer(
          ignoring: !_open,
          child: ScaleTransition(
            scale: _animation,
            child: FadeTransition(
              opacity: _controller,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DialAction(
                  icon: Icons.shuffle_rounded,
                  label: 'Shuffle',
                  onTap: () {
                    _toggle();
                    widget.onShuffle();
                  },
                ),
              ),
            ),
          ),
        ),
        IgnorePointer(
          ignoring: !_open,
          child: ScaleTransition(
            scale: _animation,
            child: FadeTransition(
              opacity: _controller,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _DialAction(
                  icon: Icons.play_arrow_rounded,
                  label: 'Play',
                  onTap: () {
                    _toggle();
                    widget.onPlay();
                  },
                ),
              ),
            ),
          ),
        ),
        FloatingActionButton(
          heroTag: 'sayuri-speed-dial',
          onPressed: _toggle,
          tooltip: _open ? 'Close' : 'Play or shuffle',
          child: AnimatedRotation(
            turns: _open ? 0.125 : 0,
            duration: const Duration(milliseconds: 220),
            child: const Icon(Icons.add_rounded),
          ),
        ),
      ],
    );
  }
}

class _DialAction extends StatelessWidget {
  const _DialAction({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: Theme.of(context).colorScheme.onSecondaryContainer),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: Theme.of(context).colorScheme.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shared scroll-to-hide chrome state for the shell.
class ChromeState {
  const ChromeState({this.fabVisible = true, this.scrollOffset = 0});

  final bool fabVisible;
  final double scrollOffset;
}

class ChromeController extends StateNotifier<ChromeState> {
  ChromeController() : super(const ChromeState());

  /// Reveals the FAB again when switching tabs.
  void reset() => state = const ChromeState();

  void onScroll(ScrollNotification notification) {
    if (notification.depth != 0) return;
    final offset = notification.metrics.pixels;
    final delta = offset - state.scrollOffset;
    if (delta.abs() < 24) {
      state = ChromeState(fabVisible: state.fabVisible, scrollOffset: offset);
      return;
    }
    state = ChromeState(
      fabVisible: !(delta > 0 && offset > 120),
      scrollOffset: offset,
    );
  }
}

final chromeProvider = StateNotifierProvider<ChromeController, ChromeState>(
  (ref) => ChromeController(),
);

/// Wraps a list so the shell's FAB hides while scrolling down.
class ScrollAware extends ConsumerWidget {
  const ScrollAware({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        ref.read(chromeProvider.notifier).onScroll(notification);
        return false;
      },
      child: child,
    );
  }
}

/// A simple two-line stats card.
class InfoCard extends StatelessWidget {
  const InfoCard({
    super.key,
    required this.title,
    required this.value,
    this.icon,
    this.onTap,
  });

  final String title;
  final String value;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: scheme.primary),
                const SizedBox(height: 10),
              ],
              Text(
                value,
                style: Theme.of(context).textTheme.titleLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A reusable confirmation dialog.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String message,
  String action = 'Confirm',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Provides the folder name for display in breadcrumbs.
String folderName(String path) {
  final parts = path.split(Platform.pathSeparator);
  final name = parts.where((p) => p.isNotEmpty).lastOrNull;
  return name ?? path;
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
