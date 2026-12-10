import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../data/player_controller.dart';
import '../data/queue.dart';

/// Cached 192x192 palette extraction so backdrop tinting never decodes
/// full-resolution artwork on the UI thread.
final nowPlayingColorsProvider =
    FutureProvider.family<(Color, Color, bool)?, String?>((ref, path) async {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final resized = ResizeImage(FileImage(file), width: 192, height: 192);
    final scheme = await ColorScheme.fromImageProvider(
      provider: resized,
      brightness: Brightness.dark,
    );
    final lum = scheme.primary.computeLuminance();
    return (scheme.primary, scheme.secondary, lum > 0.55);
  } catch (_) {
    return null;
  }
});

/// Shifts HSL lightness by [delta] while preserving hue and saturation.
Color _shiftLightness(Color color, double delta) {
  final hsl = HSLColor.fromColor(color);
  return hsl.withLightness((hsl.lightness + delta).clamp(0.06, 0.92)).toColor();
}

/// Builds the themed backdrop behind [PlayerSheet] matching all 11 styles.
class NowPlayingBackground extends ConsumerWidget {
  const NowPlayingBackground({
    super.key,
    required this.theme,
    required this.artworkPath,
    this.playing = false,
    required this.child,
  });

  final String theme;
  final String? artworkPath;
  final bool playing;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isSystemDark = Theme.of(context).brightness == Brightness.dark;
    final file = artworkPath == null ? null : File(artworkPath!);
    final hasArt = file != null && file.existsSync();
    final extracted = ref.watch(nowPlayingColorsProvider(artworkPath)).valueOrNull;
    final dominant = extracted?.$1 ?? scheme.primaryContainer;
    final secondary = extracted?.$2 ?? scheme.secondaryContainer;

    final isLightColored =
        theme == 'colored' && _shiftLightness(dominant, -0.04).computeLuminance() > 0.48;
    final forcesDarkContent = theme == 'gradient' ||
        theme == 'blur' ||
        theme == 'gradientBlur' ||
        theme == 'glow' ||
        theme == 'shimmer' ||
        theme == 'editorialBlur' ||
        theme == 'expressive' ||
        theme == 'liquid' ||
        theme == 'mist' ||
        theme == 'editorial' && hasArt && isSystemDark ||
        (theme == 'colored' && !isLightColored);

    Widget blurredArt(double sigma) {
      if (!hasArt) return const SizedBox.shrink();
      return ClipRect(
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(
            sigmaX: sigma,
            sigmaY: sigma,
            tileMode: ui.TileMode.clamp,
          ),
          child: Image.file(
            file,
            fit: BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            cacheWidth: 192,
            filterQuality: FilterQuality.low,
          ),
        ),
      );
    }

    final Widget backdrop;
    switch (theme) {
      case 'colored':
        final bg = _shiftLightness(dominant, isSystemDark ? -0.06 : 0.03);
        backdrop = ColoredBox(color: bg);
      case 'gradient':
        final top = _shiftLightness(dominant, -0.03);
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: top),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
          ],
        );
      case 'blur':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: _shiftLightness(dominant, -0.18)),
            blurredArt(30),
            ColoredBox(color: Colors.black.withValues(alpha: 0.36)),
          ],
        );
      case 'editorialBlur':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF0E0F12)),
            blurredArt(34),
            ColoredBox(color: Colors.black.withValues(alpha: 0.52)),
          ],
        );
      case 'gradientBlur':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: _shiftLightness(dominant, -0.18)),
            blurredArt(30),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.16),
                    Colors.black.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
          ],
        );
      case 'glow':
        backdrop = _GlowBackdrop(
          primary: dominant,
          secondary: secondary,
          animate: playing,
        );
      case 'shimmer':
        backdrop = _ShimmerBackdrop(
          primary: dominant,
          secondary: secondary,
          animate: playing,
        );
      case 'expressive':
        // Material 3 "expressive": a bold tonal field with a large offset
        // highlight, so the controls sit on colour rather than on the cover.
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: _shiftLightness(dominant, -0.12)),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    secondary.withValues(alpha: 0.55),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.45),
                  ],
                  stops: const [0.0, 0.55, 1.0],
                ),
              ),
            ),
          ],
        );
      case 'liquid':
        backdrop = _LiquidBackdrop(
          primary: dominant,
          secondary: secondary,
          animate: playing,
        );
      case 'mist':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0xFF14161A)),
            blurredArt(46),
            MistBackdrop(
              primary: dominant,
              secondary: secondary,
              baseColor: Colors.transparent,
              animate: playing,
            ),
          ],
        );
      case 'materialYou':
      case 'materialYou2':
        final amount = isSystemDark
            ? (theme == 'materialYou2' ? 0.34 : 0.26)
            : (theme == 'materialYou2' ? 0.18 : 0.12);
        backdrop = ColoredBox(color: Color.lerp(scheme.surface, dominant, amount)!);
      case 'editorial':
        if (hasArt) {
          final bg = isSystemDark
              ? Color.lerp(const Color(0xFF140B0D), dominant, 0.38)!
              : Color.lerp(scheme.surface, dominant, 0.14)!;
          backdrop = ColoredBox(color: bg);
        } else {
          backdrop = ColoredBox(color: scheme.surface);
        }
      default:
        backdrop = ColoredBox(color: scheme.surface);
    }

    final Widget themedChild;
    if (forcesDarkContent) {
      themedChild = Theme(
        data: Theme.of(context).copyWith(
          brightness: Brightness.dark,
          colorScheme: scheme.copyWith(
            brightness: Brightness.dark,
            primary: Color.lerp(secondary, Colors.white, 0.35),
            onSurface: Colors.white,
            onSurfaceVariant: Colors.white70,
          ),
        ),
        child: child,
      );
    } else if (isLightColored) {
      themedChild = Theme(
        data: Theme.of(context).copyWith(
          brightness: Brightness.light,
          colorScheme: scheme.copyWith(
            brightness: Brightness.light,
            onSurface: const Color(0xFF1A1C1E),
            onSurfaceVariant: const Color(0xB31A1C1E),
          ),
        ),
        child: child,
      );
    } else {
      themedChild = child;
    }

    return Material(
      color: scheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 380),
            child: SizedBox.expand(
              key: ValueKey('$theme|${artworkPath ?? ""}'),
              child: backdrop,
            ),
          ),
          themedChild,
        ],
      ),
    );
  }
}

/// Slow, overlapping colour waves for the Liquid theme (G38).
class _LiquidBackdrop extends StatefulWidget {
  const _LiquidBackdrop({
    required this.primary,
    required this.secondary,
    required this.animate,
  });

  final Color primary;
  final Color secondary;
  final bool animate;

  @override
  State<_LiquidBackdrop> createState() => _LiquidBackdropState();
}

class _LiquidBackdropState extends State<_LiquidBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _LiquidBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => DecoratedBox(
          decoration: BoxDecoration(
            color: Color.lerp(Colors.black, widget.primary, 0.22),
          ),
          child: CustomPaint(
            painter: _LiquidPainter(
              t: _controller.value,
              primary: widget.primary,
              secondary: widget.secondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _LiquidPainter extends CustomPainter {
  _LiquidPainter({
    required this.t,
    required this.primary,
    required this.secondary,
  });

  final double t;
  final Color primary;
  final Color secondary;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var wave = 0; wave < 3; wave++) {
      final path = Path();
      final phase = t * math.pi * 2 + wave * 1.7;
      final baseline = size.height * (0.42 + wave * 0.18);
      path.moveTo(0, baseline);
      for (var x = 0.0; x <= size.width; x += 12) {
        final y = baseline +
            math.sin((x / size.width) * math.pi * 2.4 + phase) *
                (18 + wave * 12);
        path.lineTo(x, y);
      }
      path
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      paint.color = Color.lerp(
        primary,
        secondary,
        wave / 3,
      )!
          .withValues(alpha: 0.32 - wave * 0.06);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _LiquidPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary;
}

class _GlowBackdrop extends StatefulWidget {
  const _GlowBackdrop({
    required this.primary,
    required this.secondary,
    required this.animate,
  });

  final Color primary;
  final Color secondary;
  final bool animate;

  @override
  State<_GlowBackdrop> createState() => _GlowBackdropState();
}

class _GlowBackdropState extends State<_GlowBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 9),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant _GlowBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          final dx = math.sin(t * math.pi * 2) * 0.18;
          final dy = math.cos(t * math.pi * 2) * 0.12;
          return DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black,
              gradient: RadialGradient(
                center: Alignment(dx, -0.38 + dy),
                radius: 1.05,
                colors: [
                  widget.primary.withValues(alpha: 0.78),
                  widget.secondary.withValues(alpha: 0.34),
                  Colors.black,
                ],
                stops: const [0.0, 0.52, 1.0],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _ShimmerBackdrop extends StatefulWidget {
  const _ShimmerBackdrop({
    required this.primary,
    required this.secondary,
    required this.animate,
  });

  final Color primary;
  final Color secondary;
  final bool animate;

  @override
  State<_ShimmerBackdrop> createState() => _ShimmerBackdropState();
}

class _ShimmerBackdropState extends State<_ShimmerBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 10),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant _ShimmerBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _tonal(Color base) {
    final hsl = HSLColor.fromColor(base);
    return hsl
        .withSaturation(math.max(hsl.saturation, 0.55))
        .withLightness(hsl.lightness.clamp(0.45, 0.70))
        .toColor();
  }

  @override
  Widget build(BuildContext context) {
    final c1 = _tonal(widget.primary);
    final c2 = _tonal(widget.secondary);
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final phase = _controller.value * math.pi * 2;
          return Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Colors.black),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(
                      0.45 * math.sin(phase),
                      -0.35 + 0.25 * math.cos(phase),
                    ),
                    radius: 0.95,
                    colors: [c1.withValues(alpha: 0.55), Colors.transparent],
                  ),
                ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: Alignment(
                      -0.45 * math.cos(phase * 0.8),
                      0.35 + 0.25 * math.sin(phase * 0.8),
                    ),
                    radius: 0.95,
                    colors: [c2.withValues(alpha: 0.45), Colors.transparent],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Animated 4-octave smoothstep noise mist backdrop for Editorial lyrics mode
/// (matching Oto's `MistView`).
class MistBackdrop extends StatefulWidget {
  const MistBackdrop({
    super.key,
    required this.primary,
    required this.secondary,
    required this.baseColor,
    required this.animate,
  });

  final Color primary;
  final Color secondary;
  final Color baseColor;
  final bool animate;

  @override
  State<MistBackdrop> createState() => _MistBackdropState();
}

class _MistBackdropState extends State<MistBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant MistBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return CustomPaint(
            painter: _MistPainter(
              phase: _controller.value * math.pi * 2,
              primary: widget.primary,
              secondary: widget.secondary,
              baseColor: widget.baseColor,
            ),
            child: const SizedBox.expand(),
          );
        },
      ),
    );
  }
}

class _MistPainter extends CustomPainter {
  _MistPainter({
    required this.phase,
    required this.primary,
    required this.secondary,
    required this.baseColor,
  });

  final double phase;
  final Color primary;
  final Color secondary;
  final Color baseColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = baseColor);
    final rect = Offset.zero & size;
    for (var octave = 0; octave < 4; octave++) {
      final t = phase * (1 + octave * 0.35);
      final cx = 0.5 + 0.38 * math.sin(t + octave * 1.4);
      final cy = 0.42 + 0.32 * math.cos(t * 0.8 + octave * 2.1);
      final color = (octave.isEven ? primary : secondary)
          .withValues(alpha: 0.22 - octave * 0.03);
      final paint = Paint()
        ..shader = ui.Gradient.radial(
          Offset(size.width * cx, size.height * cy),
          size.shortestSide * (0.75 + octave * 0.12),
          [color, Colors.transparent],
        );
      canvas.drawRect(rect, paint);
    }
    // 6-stop cubic-ramp bottom scrim to baseColor.
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, size.height * 0.25),
          Offset(0, size.height),
          [
            Colors.transparent,
            baseColor.withValues(alpha: 0.28),
            baseColor.withValues(alpha: 0.72),
            baseColor,
          ],
          const [0.0, 0.45, 0.82, 1.0],
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _MistPainter oldDelegate) =>
      oldDelegate.phase != phase ||
      oldDelegate.primary != primary ||
      oldDelegate.secondary != secondary ||
      oldDelegate.baseColor != baseColor;
}

/// Smoothly morphs between Play and Pause vector states (G31).
class AnimatedPlayPauseIcon extends StatefulWidget {
  const AnimatedPlayPauseIcon({
    super.key,
    required this.playing,
    this.size = 32,
    this.color,
  });

  final bool playing;
  final double size;
  final Color? color;

  @override
  State<AnimatedPlayPauseIcon> createState() => _AnimatedPlayPauseIconState();
}

class _AnimatedPlayPauseIconState extends State<AnimatedPlayPauseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: widget.playing ? 1.0 : 0.0,
  );

  @override
  void didUpdateWidget(covariant AnimatedPlayPauseIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing != widget.playing) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _controller.value = widget.playing ? 1.0 : 0.0;
      } else if (widget.playing) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedIcon(
      icon: AnimatedIcons.play_pause,
      progress: CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
      size: widget.size,
      color: widget.color,
    );
  }
}

/// Editorial falling-letter title animation (G31) that gently cascades
/// characters into place when the active track changes.
class FallingLetterTitle extends StatefulWidget {
  const FallingLetterTitle({
    super.key,
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle? style;

  @override
  State<FallingLetterTitle> createState() => _FallingLetterTitleState();
}

class _FallingLetterTitleState extends State<FallingLetterTitle>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
  )..forward();

  @override
  void didUpdateWidget(covariant FallingLetterTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return Text(
        widget.text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: widget.style,
      );
    }
    final effectiveStyle =
        DefaultTextStyle.of(context).style.merge(widget.style);
    final painter = TextPainter(
      text: TextSpan(text: widget.text, style: effectiveStyle),
      maxLines: 1,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final availableWidth = MediaQuery.sizeOf(context).width - 40;
    if (painter.width > availableWidth || widget.text.length > 48) {
      return MarqueeText(
        widget.text,
        style: widget.style,
      );
    }
    final chars = widget.text.split('');
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;
        return Text.rich(
          TextSpan(
            children: [
              for (var i = 0; i < chars.length; i++)
                WidgetSpan(
                  alignment: PlaceholderAlignment.baseline,
                  baseline: TextBaseline.alphabetic,
                  child: _AnimatedGlyph(
                    char: chars[i],
                    style: widget.style,
                    progress: ((t * 1.45) - (i * 0.014)).clamp(0.0, 1.0),
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}

class _AnimatedGlyph extends StatelessWidget {
  const _AnimatedGlyph({
    required this.char,
    required this.style,
    required this.progress,
  });

  final String char;
  final TextStyle? style;
  final double progress;

  @override
  Widget build(BuildContext context) {
    final eased = Curves.easeOutCubic.transform(progress);
    return Transform.translate(
      offset: Offset(0, (1 - eased) * -8),
      child: Opacity(
        opacity: eased,
        child: Text(char, style: style),
      ),
    );
  }
}

/// Editorial / Editorial Blur header bar: collapse chevron, audio route pill,
/// cast button, and menu button.
class EditorialTopBar extends StatelessWidget {
  const EditorialTopBar({
    super.key,
    required this.onCollapse,
    required this.onMore,
    required this.castButton,
    required this.routeLabel,
    required this.blurVariant,
  });

  final VoidCallback onCollapse;
  final VoidCallback onMore;
  final Widget castButton;
  final String routeLabel;
  final bool blurVariant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pillBg = blurVariant
        ? Colors.white.withValues(alpha: 0.12)
        : scheme.surfaceContainerHigh;
    final border = blurVariant
        ? Border.all(color: Colors.white.withValues(alpha: 0.14), width: 0.5)
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(15, 8, 15, 4),
      child: Row(
        children: [
          _EditorialIconPill(
            icon: Icons.keyboard_arrow_down_rounded,
            tooltip: 'Collapse',
            background: pillBg,
            border: border,
            onTap: onCollapse,
          ),
          const Spacer(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 220),
            child: Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: pillBg,
                borderRadius: BorderRadius.circular(20),
                border: border,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.speaker_group_rounded,
                    size: 16,
                    color: scheme.onSurface,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      routeLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          castButton,
          const SizedBox(width: 4),
          _EditorialIconPill(
            icon: Icons.more_vert_rounded,
            tooltip: 'More',
            background: pillBg,
            border: border,
            onTap: onMore,
          ),
        ],
      ),
    );
  }
}

class _EditorialIconPill extends StatelessWidget {
  const _EditorialIconPill({
    required this.icon,
    required this.tooltip,
    required this.background,
    required this.border,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final Color background;
  final Border? border;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: background,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: border?.top ?? BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: SizedBox(
            width: 40,
            height: 40,
            child: Icon(icon, size: 22),
          ),
        ),
      ),
    );
  }
}

/// Editorial transport row: wide rounded-pill skip buttons + 28dp-radius play/pause.
class EditorialTransportRow extends StatelessWidget {
  const EditorialTransportRow({
    super.key,
    required this.state,
    required this.controller,
    required this.blurVariant,
  });

  final PlayerState state;
  final PlayerController controller;
  final bool blurVariant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final skipBg = blurVariant
        ? Colors.white.withValues(alpha: 0.14)
        : scheme.surfaceContainerHighest;
    final side = blurVariant
        ? BorderSide(color: Colors.white.withValues(alpha: 0.14), width: 0.5)
        : BorderSide.none;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 800, maxHeight: 76),
        child: SizedBox(
          height: 76,
          child: Row(
            children: [
              Expanded(
                flex: 10,
                child: Material(
                  color: skipBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: side,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: controller.skipToPrevious,
                    child: Center(
                      child: Icon(
                        Icons.skip_previous_rounded,
                        size: 30,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 12,
                child: Material(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(28),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(28),
                    onTap: controller.toggle,
                    child: Center(
                      child: state.buffering
                          ? SizedBox(
                              width: 28,
                              height: 28,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                color: scheme.onPrimary,
                              ),
                            )
                          : AnimatedPlayPauseIcon(
                              playing: state.playing,
                              size: 36,
                              color: scheme.onPrimary,
                            ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 10,
                child: Material(
                  color: skipBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: side,
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: controller.skipToNext,
                    child: Center(
                      child: Icon(
                        Icons.skip_next_rounded,
                        size: 30,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Editorial volume + shuffle/repeat/favorite rail (`#row_rail`).
class EditorialToggleRail extends StatelessWidget {
  const EditorialToggleRail({
    super.key,
    required this.state,
    required this.controller,
    required this.isFavorite,
    required this.onToggleFavorite,
    required this.blurVariant,
  });

  final PlayerState state;
  final PlayerController controller;
  final bool isFavorite;
  final VoidCallback onToggleFavorite;
  final bool blurVariant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final railBg = blurVariant
        ? Colors.white.withValues(alpha: 0.12)
        : scheme.surfaceContainerHigh;

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: railBg,
          borderRadius: BorderRadius.circular(18),
          border: blurVariant
              ? Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 0.5,
                )
              : null,
        ),
        child: Row(
          children: [
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                  overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                ),
                child: Slider(
                  value: state.volume.clamp(0.0, 1.0),
                  onChanged: controller.setVolume,
                ),
              ),
            ),
            Icon(
              state.volume <= 0.01
                  ? Icons.volume_off_rounded
                  : Icons.volume_up_rounded,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            Container(
              width: 1,
              height: 22,
              margin: const EdgeInsets.symmetric(horizontal: 10),
              color: scheme.onSurface.withValues(alpha: 0.16),
            ),
            _RailToggle(
              icon: Icons.shuffle_rounded,
              active: state.shuffle != ShuffleMode.off,
              tooltip: 'Shuffle',
              onTap: () => controller.setShuffle(
                state.shuffle == ShuffleMode.off
                    ? ShuffleMode.songs
                    : ShuffleMode.off,
              ),
            ),
            const SizedBox(width: 6),
            _RailToggle(
              icon: state.repeat == RepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              active: state.repeat != RepeatMode.off,
              tooltip: 'Repeat',
              onTap: () => controller.setRepeat(
                switch (state.repeat) {
                  RepeatMode.off => RepeatMode.all,
                  RepeatMode.all => RepeatMode.one,
                  RepeatMode.one => RepeatMode.off,
                },
              ),
            ),
            const SizedBox(width: 6),
            _RailToggle(
              icon: isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              active: isFavorite,
              activeColor: const Color(0xFFE5534B),
              tooltip: 'Favorite',
              onTap: onToggleFavorite,
            ),
          ],
        ),
      ),
    );
  }
}

class _RailToggle extends StatelessWidget {
  const _RailToggle({
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onTap,
    this.activeColor,
  });

  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: active
            ? (activeColor ?? scheme.primary).withValues(alpha: 0.18)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(
              icon,
              size: 18,
              color: active
                  ? (activeColor ?? scheme.primary)
                  : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

/// Editorial bottom scrollable action chips (`Queue`, `Lyrics`, `Sleep timer`,
/// `Speed`, `Equalizer`).
class EditorialChipsRow extends StatelessWidget {
  const EditorialChipsRow({
    super.key,
    required this.showLyrics,
    required this.sleepRemaining,
    required this.onQueue,
    required this.onLyrics,
    required this.onSleepTimer,
    required this.onSpeed,
    required this.onEqualizer,
    required this.blurVariant,
  });

  final bool showLyrics;
  final Duration? sleepRemaining;
  final VoidCallback onQueue;
  final VoidCallback onLyrics;
  final VoidCallback onSleepTimer;
  final VoidCallback onSpeed;
  final VoidCallback onEqualizer;
  final bool blurVariant;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = blurVariant
        ? Colors.white.withValues(alpha: 0.12)
        : scheme.surfaceContainerHigh;

    Widget chip({
      required IconData icon,
      required String label,
      required VoidCallback onTap,
      bool active = false,
    }) {
      return Material(
        color: active ? scheme.primaryContainer : bg,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: active
                      ? scheme.onPrimaryContainer
                      : scheme.onSurface.withValues(alpha: 0.9),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: active
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface.withValues(alpha: 0.9),
                      ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            chip(
              icon: Icons.queue_music_rounded,
              label: 'Queue',
              onTap: onQueue,
            ),
            const SizedBox(width: 8),
            chip(
              icon: showLyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
              label: 'Lyrics',
              active: showLyrics,
              onTap: onLyrics,
            ),
            const SizedBox(width: 8),
            chip(
              icon: Icons.bedtime_outlined,
              label: sleepRemaining != null
                  ? formatDuration(sleepRemaining!)
                  : 'Sleep timer',
              active: sleepRemaining != null,
              onTap: onSleepTimer,
            ),
            const SizedBox(width: 8),
            chip(
              icon: Icons.speed_rounded,
              label: 'Speed',
              onTap: onSpeed,
            ),
            const SizedBox(width: 8),
            chip(
              icon: Icons.equalizer_rounded,
              label: 'Equalizer',
              onTap: onEqualizer,
            ),
          ],
        ),
      ),
    );
  }
}

/// Material You transport row: 46dp prev/next + 76dp rounded-pill play/pause card.
class MaterialYouControls extends StatelessWidget {
  const MaterialYouControls({
    super.key,
    required this.state,
    required this.controller,
  });

  final PlayerState state;
  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Previous',
          iconSize: 30,
          onPressed: controller.skipToPrevious,
          icon: const Icon(Icons.skip_previous_rounded),
          style: IconButton.styleFrom(
            fixedSize: const Size(52, 52),
          ),
        ),
        const SizedBox(width: 20),
        SizedBox(
          width: 76,
          height: 76,
          child: Material(
            color: scheme.primaryContainer,
            borderRadius: BorderRadius.circular(48),
            child: InkWell(
              borderRadius: BorderRadius.circular(48),
              onTap: controller.toggle,
              child: Center(
                child: state.buffering
                    ? SizedBox(
                        width: 28,
                        height: 28,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: scheme.onPrimaryContainer,
                        ),
                      )
                    : AnimatedPlayPauseIcon(
                        playing: state.playing,
                        size: 34,
                        color: scheme.onPrimaryContainer,
                      ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        IconButton(
          tooltip: 'Next',
          iconSize: 30,
          onPressed: controller.skipToNext,
          icon: const Icon(Icons.skip_next_rounded),
          style: IconButton.styleFrom(
            fixedSize: const Size(52, 52),
          ),
        ),
      ],
    );
  }
}
