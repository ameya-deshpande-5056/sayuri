import 'package:flutter/material.dart';

/// A–Z fast scroller with a 1:1 draggable thumb pill and floating teardrop
/// letter badge.
class OtoFastScroller extends StatefulWidget {
  const OtoFastScroller({
    super.key,
    required this.controller,
    required this.labels,
    required this.child,
  });

  final ScrollController controller;
  final List<String> labels;
  final Widget child;

  @override
  State<OtoFastScroller> createState() => _OtoFastScrollerState();
}

class _OtoFastScrollerState extends State<OtoFastScroller> {
  static const double _thumbHeight = 48.0;

  double _thumbRatio = 0.0;
  bool _dragging = false;
  bool _scrollable = false;
  String _dragLetter = '';

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void didUpdateWidget(covariant OtoFastScroller oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onScroll);
      widget.controller.addListener(_onScroll);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _onScroll());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !widget.controller.hasClients) return;
    final pos = widget.controller.position;
    final max = pos.maxScrollExtent;
    final canScroll = max > 40.0 && widget.labels.length > 8;
    if (canScroll != _scrollable) {
      setState(() => _scrollable = canScroll);
    }
    if (_dragging || max <= 0) return;
    final ratio = (pos.pixels / max).clamp(0.0, 1.0);
    if ((ratio - _thumbRatio).abs() > 0.002) {
      setState(() => _thumbRatio = ratio);
    }
  }

  String _letterForRatio(double ratio) {
    if (widget.labels.isEmpty) return '#';
    final index =
        (ratio * (widget.labels.length - 1)).round().clamp(0, widget.labels.length - 1);
    final raw = widget.labels[index].trim();
    if (raw.isEmpty) return '#';
    final first = raw.substring(0, 1).toUpperCase();
    return RegExp(r'[A-Z]').hasMatch(first) ? first : '#';
  }

  void _scrubTo(double nextRatio) {
    if (!widget.controller.hasClients) return;
    final max = widget.controller.position.maxScrollExtent;
    if (max <= 0) return;
    widget.controller.jumpTo((nextRatio * max).clamp(0.0, max));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final trackHeight =
            (constraints.maxHeight - _thumbHeight - 24).clamp(40.0, 2000.0);
        final topOffset = 12.0 + (_thumbRatio * trackHeight);

        return Stack(
          children: [
            widget.child,
            if (_scrollable)
              Positioned(
                top: topOffset,
                right: 2,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) {
                    setState(() {
                      _dragging = true;
                      _dragLetter = _letterForRatio(_thumbRatio);
                    });
                  },
                  onVerticalDragUpdate: (details) {
                    final nextRatio =
                        ((_thumbRatio * trackHeight + details.delta.dy) /
                                trackHeight)
                            .clamp(0.0, 1.0);
                    setState(() {
                      _thumbRatio = nextRatio;
                      _dragLetter = _letterForRatio(nextRatio);
                    });
                    _scrubTo(nextRatio);
                  },
                  onVerticalDragEnd: (_) => setState(() => _dragging = false),
                  onVerticalDragCancel: () => setState(() => _dragging = false),
                  child: SizedBox(
                    width: 34,
                    height: _thumbHeight,
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 120),
                        width: _dragging ? 26 : 22,
                        height: _thumbHeight,
                        decoration: BoxDecoration(
                          color: _dragging
                              ? scheme.primary
                              : scheme.surfaceContainerHighest
                                  .withValues(alpha: 0.9),
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.18),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: Icon(
                          Icons.unfold_more_rounded,
                          size: 15,
                          color: _dragging
                              ? scheme.onPrimary
                              : scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_scrollable && _dragging)
              Positioned(
                top: (topOffset - 4).clamp(8.0, constraints.maxHeight - 64),
                right: 42,
                child: Material(
                  color: scheme.primary,
                  elevation: 4,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(28),
                    topRight: Radius.circular(28),
                    bottomLeft: Radius.circular(28),
                    bottomRight: Radius.circular(4),
                  ),
                  child: SizedBox(
                    width: 56,
                    height: 56,
                    child: Center(
                      child: Text(
                        _dragLetter,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.w700,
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
  }
}
