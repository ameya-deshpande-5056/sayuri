import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../data/autoeq.dart';
import '../data/equalizer.dart';

/// The graphic equalizer with bass boost, virtualizer and AutoEq.
class EqualizerPage extends ConsumerWidget {
  const EqualizerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final count = EqBandCount.fromBands(settings.equalizerBands);
    final labels = EqBands.labels(count);
    final gains = settings.equalizerGains.take(count.bands).toList();
    final preset = presetById(settings.equalizerPreset);
    final scheme = Theme.of(context).colorScheme;
    final profile = _profileFor(settings.autoEqProfileId);

    void setGain(int index, double value) {
      final next = [...settings.equalizerGains];
      while (next.length < count.bands) {
        next.add(0);
      }
      next[index] = value.clamp(-12.0, 12.0);
      controller.update((s) => s.copyWith(
            equalizerGains: next,
            equalizerPreset: 'custom',
          ));
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Equalizer'),
        actions: [
          IconButton(
            tooltip: 'AutoEq profiles',
            onPressed: () => context.push('/autoeq'),
            icon: const Icon(Icons.hearing_rounded),
          ),
          IconButton(
            tooltip: 'Reset',
            onPressed: () => controller.update(
              (s) => s.copyWith(
                equalizerGains: List<double>.filled(32, 0),
                equalizerPreset: 'flat',
                bassBoost: 0,
                virtualizer: 0,
                clearAutoEqProfile: true,
              ),
            ),
            icon: const Icon(Icons.restart_alt_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          SwitchListTile(
            title: const Text('Equalizer'),
            subtitle: Text(settings.equalizerEnabled
                ? 'Applied to the ${count.label} layout'
                : 'Off — the mix passes through untouched'),
            value: settings.equalizerEnabled,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(equalizerEnabled: value)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SegmentedPills<EqBandCount>(
              values: EqBandCount.values,
              selected: count,
              labelBuilder: (value) => value.label,
              onSelected: (value) => controller.update((s) {
                final bands = value.bands;
                final next = List<double>.of(s.equalizerGains);
                while (next.length < bands) {
                  next.add(0);
                }
                next.removeRange(bands, next.length);
                final presetGains =
                    presetById(s.equalizerPreset).gainsFor(value);
                return s.copyWith(
                  equalizerBands: bands,
                  equalizerGains:
                      preset.id == 'custom' ? next : presetGains,
                );
              }),
            ),
          ),
          const SizedBox(height: 8),
          if (profile != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                color: scheme.tertiaryContainer,
                child: ListTile(
                  leading: Icon(Icons.hearing_rounded,
                      color: scheme.onTertiaryContainer),
                  title: Text(
                    '${profile.name} profile',
                    style: TextStyle(color: scheme.onTertiaryContainer),
                  ),
                  subtitle: Text(
                    'Preamp ${profile.preampDb.toStringAsFixed(1)} dB · '
                    '${profile.filters.length} parametric bands',
                    style: TextStyle(color: scheme.onTertiaryContainer),
                  ),
                  trailing: IconButton(
                    tooltip: 'Remove AutoEq profile',
                    onPressed: () => controller.update(
                      (s) => s.copyWith(clearAutoEqProfile: true),
                    ),
                    icon: Icon(Icons.close_rounded,
                        color: scheme.onTertiaryContainer),
                  ),
                ),
              ),
            ),
          SizedBox(
            height: 300,
            child: Row(
              children: [
                SizedBox(
                  width: 36,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('+12',
                            style: Theme.of(context).textTheme.labelSmall),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 44),
                        child: Text('−12',
                            style: Theme.of(context).textTheme.labelSmall),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    itemCount: count.bands,
                    itemBuilder: (context, index) {
                      final gain = index < gains.length ? gains[index] : 0.0;
                      return SizedBox(
                        width: 40,
                        child: Column(
                          children: [
                            Expanded(
                              child: RotatedBox(
                                quarterTurns: 3,
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    trackHeight: 4,
                                    thumbShape: _CapsuleSliderThumbShape(
                                      accent: scheme.primary,
                                      surface: scheme.surfaceContainerHighest,
                                    ),
                                  ),
                                  child: Slider(
                                    value: gain.clamp(-12, 12),
                                    min: -12,
                                    max: 12,
                                    divisions: 48,
                                    onChanged: settings.equalizerEnabled
                                        ? (value) => setGain(index, value)
                                        : null,
                                  ),
                                ),
                              ),
                            ),
                            Text(
                              labels[index],
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              gain >= 0
                                  ? '+${gain.toStringAsFixed(1)}'
                                  : gain.toStringAsFixed(1),
                              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: scheme.primary,
                                  ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
          const _Header('Presets'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in eqPresets)
                ChoiceChip(
                  label: Text(option.name),
                  selected: settings.equalizerPreset == option.id,
                  showCheckmark: false,
                  onSelected: (_) => controller.update(
                    (s) => s.copyWith(
                      equalizerPreset: option.id,
                      equalizerGains: [
                        ...option.gainsFor(EqBandCount.fromBands(s.equalizerBands)),
                        ...List<double>.filled(
                          32 - s.equalizerBands,
                          0,
                        ),
                      ].take(32).toList(),
                      clearAutoEqProfile: true,
                    ),
                  ),
                ),
            ],
          ),
          const _Header('Effects'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _RotaryKnob(
                  label: 'Bass boost',
                  value: settings.bassBoost,
                  max: BoostSettings.maxBassBoost,
                  enabled: settings.equalizerEnabled,
                  onChanged: (value) =>
                      controller.update((s) => s.copyWith(bassBoost: value)),
                ),
                _RotaryKnob(
                  label: 'Surround',
                  value: settings.virtualizer,
                  max: BoostSettings.maxVirtualizer,
                  enabled: settings.equalizerEnabled,
                  onChanged: (value) =>
                      controller.update((s) => s.copyWith(virtualizer: value)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Equalizer curves are stored on the device and applied by the '
              'active playback engine. Hardware equalizer support depends on '
              'the audio effects the device exposes.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }

  static AutoEqProfile? _profileFor(String? id) {
    if (id == null) return null;
    for (final profile in builtInAutoEqProfiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }
}

class _Header extends StatelessWidget {
  const _Header(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

class _CapsuleSliderThumbShape extends SliderComponentShape {
  const _CapsuleSliderThumbShape({
    required this.accent,
    required this.surface,
  });

  final Color accent;
  final Color surface;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(18, 32);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 18, height: 30),
      const Radius.circular(9),
    );
    canvas.drawRRect(rect, Paint()..color = surface);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = accent.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.drawLine(
      Offset(center.dx, center.dy - 6),
      Offset(center.dx, center.dy + 6),
      Paint()
        ..color = accent
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round,
    );
  }
}

/// Dual-axis rotary knob (responds to both vertical and horizontal drags).
class _RotaryKnob extends StatelessWidget {
  const _RotaryKnob({
    required this.label,
    required this.value,
    required this.max,
    required this.enabled,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double max;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fraction = (value / max).clamp(0.0, 1.0);

    void handleDrag(Offset delta) {
      if (!enabled) return;
      final nextFraction =
          (fraction + (-delta.dy + delta.dx) / 140.0).clamp(0.0, 1.0);
      onChanged(nextFraction * max);
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragUpdate: (d) => handleDrag(d.delta),
          onHorizontalDragUpdate: (d) => handleDrag(d.delta),
          child: SizedBox(
            width: 112,
            height: 112,
            child: CustomPaint(
              painter: _RotaryKnobPainter(
                fraction: fraction,
                activeColor:
                    enabled ? scheme.primary : scheme.onSurfaceVariant,
                trackColor: scheme.surfaceContainerHighest,
                knobColor: scheme.surfaceContainerHigh,
              ),
              child: Center(
                child: Text(
                  '${(fraction * 100).round()}%',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(label, style: Theme.of(context).textTheme.labelLarge),
      ],
    );
  }
}

class _RotaryKnobPainter extends CustomPainter {
  const _RotaryKnobPainter({
    required this.fraction,
    required this.activeColor,
    required this.trackColor,
    required this.knobColor,
  });

  final double fraction;
  final Color activeColor;
  final Color trackColor;
  final Color knobColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;
    const startAngle = 0.75 * math.pi;
    const totalSweep = 1.5 * math.pi;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      totalSweep,
      false,
      Paint()
        ..color = trackColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      totalSweep * fraction,
      false,
      Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round,
    );

    canvas.drawCircle(center, radius - 10, Paint()..color = knobColor);

    final angle = startAngle + totalSweep * fraction;
    final dotCenter = Offset(
      center.dx + math.cos(angle) * (radius - 18),
      center.dy + math.sin(angle) * (radius - 18),
    );
    canvas.drawCircle(dotCenter, 4, Paint()..color = activeColor);
  }

  @override
  bool shouldRepaint(covariant _RotaryKnobPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.activeColor != activeColor;
}
