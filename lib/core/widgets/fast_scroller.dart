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

class _FastScrollState {
  const _FastScrollState({
    this.ratio = 0.0,
    this.dragging = false,
    this.scrollable = false,
    this.letter = '',
  });

  final double ratio;
  final bool dragging;
  final bool scrollable;
  final String letter;

  _FastScrollState copyWith({
    double? ratio,
    bool? dragging,
    bool? scrollable,
    String? letter,
  }) =>
      _FastScrollState(
        ratio: ratio ?? this.ratio,
        dragging: dragging ?? this.dragging,
        scrollable: scrollable ?? this.scrollable,
        letter: letter ?? this.letter,
      );
}

class _OtoFastScrollerState extends State<OtoFastScroller> {
  static const double _thumbHeight = 48.0;

  // Kept in a ValueNotifier so dragging the thumb never rebuilds widget.child.
  final ValueNotifier<_FastScrollState> _state =
      ValueNotifier(const _FastScrollState());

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
    _state.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!mounted || !widget.controller.hasClients) return;
    final pos = widget.controller.position;
    final max = pos.maxScrollExtent;
    final current = _state.value;
    final canScroll = max > 40.0 && widget.labels.length > 8;
    if (current.dragging || max <= 0) {
      if (canScroll != current.scrollable) {
        _state.value = current.copyWith(scrollable: canScroll);
      }
      return;
    }
    final ratio = (pos.pixels / max).clamp(0.0, 1.0);
    if (canScroll != current.scrollable || (ratio - current.ratio).abs() > 0.002) {
      _state.value = current.copyWith(scrollable: canScroll, ratio: ratio);
    }
  }

  String _letterForRatio(double ratio) {
    if (widget.labels.isEmpty) return '#';
    final index = (ratio * (widget.labels.length - 1))
        .round()
        .clamp(0, widget.labels.length - 1);
    final raw = widget.labels[index].trimLeft();
    if (raw.isEmpty) return '#';
    final first = raw.substring(0, 1).toUpperCase();
    final code = first.codeUnitAt(0);
    return (code >= 65 && code <= 90) ? first : '#';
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

        return Stack(
          children: [
            widget.child,
            ValueListenableBuilder<_FastScrollState>(
              valueListenable: _state,
              builder: (context, s, _) {
                if (!s.scrollable) return const SizedBox.shrink();
                final topOffset = 12.0 + (s.ratio * trackHeight);
                return Stack(
                  children: [
                    Positioned(
                      top: topOffset,
                      right: 2,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onVerticalDragStart: (_) {
                          _state.value = _state.value.copyWith(
                            dragging: true,
                            letter: _letterForRatio(_state.value.ratio),
                          );
                        },
                        onVerticalDragUpdate: (details) {
                          final nextRatio =
                              ((_state.value.ratio * trackHeight +
                                          details.delta.dy) /
                                      trackHeight)
                                  .clamp(0.0, 1.0);
                          _state.value = _state.value.copyWith(
                            ratio: nextRatio,
                            letter: _letterForRatio(nextRatio),
                          );
                          _scrubTo(nextRatio);
                        },
                        onVerticalDragEnd: (_) =>
                            _state.value = _state.value.copyWith(dragging: false),
                        onVerticalDragCancel: () =>
                            _state.value = _state.value.copyWith(dragging: false),
                        child: SizedBox(
                          width: 34,
                          height: _thumbHeight,
                          child: Align(
                            alignment: Alignment.centerRight,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 120),
                              width: s.dragging ? 26 : 22,
                              height: _thumbHeight,
                              decoration: BoxDecoration(
                                color: s.dragging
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
                                color: s.dragging
                                    ? scheme.onPrimary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (s.dragging)
                      Positioned(
                        top: (topOffset - 4)
                            .clamp(8.0, constraints.maxHeight - 64),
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
                                s.letter,
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(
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
            ),
          ],
        );
      },
    );
  }
}
