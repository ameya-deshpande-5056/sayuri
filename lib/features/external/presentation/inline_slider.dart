import 'package:flutter/material.dart';

/// Custom pill-track + vertical-bar-thumb seekbar matching the popup player's
/// `InlineSliderView` geometry (6 dp track, 4×24 dp thumb, 2 dp thumb radius,
/// 3 dp track radius, and end-cap dot).
class InlineSlider extends StatefulWidget {
  const InlineSlider({
    super.key,
    required this.value,
    required this.max,
    this.onDragging,
    this.onCommitted,
  });

  final double value;
  final double max;
  final ValueChanged<double>? onDragging;
  final ValueChanged<double>? onCommitted;

  @override
  State<InlineSlider> createState() => _InlineSliderState();
}

class _InlineSliderState extends State<InlineSlider> {
  double? _dragValue;

  double get _effectiveMax => widget.max <= 0 ? 1.0 : widget.max;

  double _valueFromDx(double dx, double width) {
    const horizontalPad = 2.0;
    final usable = (width - horizontalPad * 2).clamp(1.0, double.infinity);
    final t = ((dx - horizontalPad) / usable).clamp(0.0, 1.0);
    return t * _effectiveMax;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final displayValue =
        (_dragValue ?? widget.value).clamp(0.0, _effectiveMax);
    final fraction = (displayValue / _effectiveMax).clamp(0.0, 1.0);

    final percent = (fraction * 100).round();
    final step = (_effectiveMax * 0.05).clamp(1.0, double.infinity);
    final increasedValue = (displayValue + step).clamp(0.0, _effectiveMax);
    final decreasedValue = (displayValue - step).clamp(0.0, _effectiveMax);
    final increasedPercent = ((increasedValue / _effectiveMax) * 100).round();
    final decreasedPercent = ((decreasedValue / _effectiveMax) * 100).round();

    return Semantics(
      label: 'Playback position',
      value: '$percent%',
      increasedValue: '$increasedPercent%',
      decreasedValue: '$decreasedPercent%',
      slider: true,
      onIncrease: widget.onCommitted != null
          ? () => widget.onCommitted!(increasedValue)
          : null,
      onDecrease: widget.onCommitted != null
          ? () => widget.onCommitted!(decreasedValue)
          : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (details) {
          final box = context.findRenderObject() as RenderBox?;
          if (box == null) return;
          final next = _valueFromDx(details.localPosition.dx, box.size.width);
          setState(() => _dragValue = next);
          widget.onDragging?.call(next);
        },
        onHorizontalDragUpdate: (details) {
          final box = context.findRenderObject() as RenderBox?;
          if (box == null) return;
          final next = _valueFromDx(details.localPosition.dx, box.size.width);
          setState(() => _dragValue = next);
          widget.onDragging?.call(next);
        },
        onHorizontalDragEnd: (_) {
          final committed = _dragValue;
          setState(() => _dragValue = null);
          if (committed != null) {
            widget.onCommitted?.call(committed);
          }
        },
        onHorizontalDragCancel: () {
          setState(() => _dragValue = null);
        },
        onTapUp: (details) {
          final box = context.findRenderObject() as RenderBox?;
          if (box == null) return;
          final next = _valueFromDx(details.localPosition.dx, box.size.width);
          widget.onCommitted?.call(next);
        },
        child: SizedBox(
          height: 32,
          width: double.infinity,
          child: CustomPaint(
            painter: _InlineSliderPainter(
              fraction: fraction,
              activeColor: scheme.primary,
              inactiveColor: scheme.surfaceContainerHigh,
              endDotColor: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

class _InlineSliderPainter extends CustomPainter {
  _InlineSliderPainter({
    required this.fraction,
    required this.activeColor,
    required this.inactiveColor,
    required this.endDotColor,
  });

  final double fraction;
  final Color activeColor;
  final Color inactiveColor;
  final Color endDotColor;

  @override
  void paint(Canvas canvas, Size size) {
    const trackHeight = 6.0;
    const trackRadius = 3.0;
    const thumbWidth = 4.0;
    const thumbHeight = 24.0;
    const thumbRadius = 2.0;
    const endDotSize = 4.0;

    final centerY = size.height / 2;
    final trackRect = Rect.fromLTWH(
      0,
      centerY - trackHeight / 2,
      size.width,
      trackHeight,
    );

    // Inactive background track.
    canvas.drawRRect(
      RRect.fromRectAndRadius(trackRect, const Radius.circular(trackRadius)),
      Paint()..color = inactiveColor,
    );

    // Active filled track up to the thumb.
    final thumbX = (size.width * fraction).clamp(0.0, size.width);
    if (thumbX > 0) {
      final activeRect = Rect.fromLTWH(
        0,
        centerY - trackHeight / 2,
        thumbX,
        trackHeight,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(activeRect, const Radius.circular(trackRadius)),
        Paint()..color = activeColor,
      );
    }

    // End-cap dot when not at the very end.
    if (fraction < 0.985 && size.width > endDotSize * 2) {
      final dotRect = Rect.fromLTWH(
        size.width - endDotSize - 1,
        centerY - endDotSize / 2,
        endDotSize,
        endDotSize,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(dotRect, const Radius.circular(2.0)),
        Paint()..color = endDotColor,
      );
    }

    // Vertical pill thumb.
    final clampedThumbCenterX =
        thumbX.clamp(thumbWidth / 2, size.width - thumbWidth / 2);
    final thumbRect = Rect.fromCenter(
      center: Offset(clampedThumbCenterX, centerY),
      width: thumbWidth,
      height: thumbHeight,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(thumbRect, const Radius.circular(thumbRadius)),
      Paint()..color = activeColor,
    );
  }

  @override
  bool shouldRepaint(covariant _InlineSliderPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.inactiveColor != inactiveColor ||
      oldDelegate.endDotColor != endDotColor;
}
