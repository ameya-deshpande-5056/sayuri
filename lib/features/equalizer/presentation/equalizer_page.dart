import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../data/autoeq.dart';
import '../data/equalizer.dart';

/// Oto Music's Equalizer screen with band sliders, presets, AutoEq, and DSP effects.
class EqualizerPage extends ConsumerWidget {
  const EqualizerPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final count = EqBandCount.fromBands(settings.equalizerBands);
    final labels = EqBands.labels(count);
    final gains = settings.equalizerGains.take(count.bands).toList();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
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
        scrolledUnderElevation: 0,
        actions: [
          IconButton(
            tooltip: 'Reset equalizer',
            onPressed: () => controller.update(
              (s) => s.copyWith(
                equalizerGains: List<double>.filled(32, 0),
                equalizerPreset: 'flat',
                bassBoost: 0,
                virtualizer: 0,
                volumeBoostDb: 0,
                clearAutoEqProfile: true,
              ),
            ),
            icon: const Icon(Icons.graphic_eq_rounded),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Switch(
              value: settings.equalizerEnabled,
              onChanged: (value) =>
                  controller.update((s) => s.copyWith(equalizerEnabled: value)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 2),
            child: Text(
              '${count.bands} BANDS  ·  ±15 DB',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.2,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Text(
              'Equalizer',
              style: text.headlineLarge?.copyWith(
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.8,
              ),
            ),
          ),
          // Band sliders card with dashed dB grid
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 14),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
            ),
            child: SizedBox(
              height: 290,
              child: Stack(
                children: [
                  Positioned.fill(
                    bottom: 46,
                    child: CustomPaint(
                      painter: _EqGridPainter(
                        lineColor:
                            scheme.outlineVariant.withValues(alpha: 0.35),
                        labelColor: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      const SizedBox(width: 28),
                      Expanded(
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          itemCount: count.bands,
                          itemBuilder: (context, index) {
                            final gain =
                                index < gains.length ? gains[index] : 0.0;
                            final rounded = gain.round();
                            return SizedBox(
                              width: 52,
                              child: Column(
                                children: [
                                  Expanded(
                                    child: RotatedBox(
                                      quarterTurns: 3,
                                      child: SliderTheme(
                                        data: SliderTheme.of(context).copyWith(
                                          trackHeight: 2.5,
                                          activeTrackColor:
                                              scheme.outlineVariant,
                                          inactiveTrackColor:
                                              scheme.outlineVariant,
                                          thumbShape: _OtoCapsuleThumbShape(
                                            fill: settings.equalizerEnabled
                                                ? scheme.primary
                                                    .withValues(alpha: 0.45)
                                                : scheme.surfaceContainerHighest,
                                            border: settings.equalizerEnabled
                                                ? scheme.primary
                                                : scheme.outlineVariant,
                                          ),
                                          overlayShape:
                                              const RoundSliderOverlayShape(
                                            overlayRadius: 16,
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
                                  const SizedBox(height: 6),
                                  Text(
                                    labels[index],
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '$rounded',
                                    style: text.labelSmall?.copyWith(
                                      color: settings.equalizerEnabled
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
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
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Horizontal preset pills
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: eqPresets.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final option = eqPresets[index];
                final selected = settings.equalizerPreset == option.id;
                return Material(
                  color: selected
                      ? scheme.primary.withValues(alpha: 0.25)
                      : Colors.transparent,
                  shape: StadiumBorder(
                    side: BorderSide(
                      color: selected
                          ? Colors.transparent
                          : scheme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => controller.update(
                      (s) => s.copyWith(
                        equalizerPreset: option.id,
                        equalizerGains: [
                          ...option.gainsFor(
                            EqBandCount.fromBands(s.equalizerBands),
                          ),
                          ...List<double>.filled(32 - s.equalizerBands, 0),
                        ].take(32).toList(),
                        clearAutoEqProfile: true,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 8,
                      ),
                      child: Center(
                        child: Text(
                          option.name,
                          style: text.labelLarge?.copyWith(
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 18),
          // AUTO EQ card
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AUTO EQ',
                  style: text.labelMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    _DashedHeadphonesBox(
                      color: scheme.outlineVariant.withValues(alpha: 0.7),
                      iconColor: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            profile == null
                                ? 'No headphones selected'
                                : profile.name,
                            style: text.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            profile == null
                                ? 'Pick your model for a tuned correction curve'
                                : 'Preamp ${profile.preampDb.toStringAsFixed(1)} dB · ${profile.filters.length} filters',
                            style: text.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (profile != null)
                      IconButton(
                        tooltip: 'Clear AutoEq profile',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => controller.update(
                          (s) => s.copyWith(clearAutoEqProfile: true),
                        ),
                      ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 10,
                        ),
                      ),
                      onPressed: () => showSelectHeadphonesSheet(context, ref),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Select'),
                          SizedBox(width: 4),
                          Icon(Icons.chevron_right_rounded, size: 18),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                if (profile != null)
                  SizedBox(
                    height: 64,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: _AutoEqMiniCurvePainter(
                        profile: profile,
                        color: scheme.primary,
                        gridColor:
                            scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                  )
                else
                  Row(
                    children: [
                      Text(
                        '+10',
                        style: text.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Divider(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                child: Text(
                                  'NO CORRECTION APPLIED',
                                  style: text.labelSmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    letterSpacing: 1.0,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Divider(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.4),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Text(
                        '-10',
                        style: text.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '20 HZ',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '1 KHZ',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      '20 KHZ',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          // Bass boost / Surround sound / Volume boost card
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(24),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _EffectSliderRow(
                  title: 'Bass boost',
                  subtitle:
                      'Lifts the bottom two octaves without touching the rest of the curve.',
                  statusLabel: settings.bassBoost < 0.01
                      ? 'off'
                      : '${((settings.bassBoost / BoostSettings.maxBassBoost) * 100).round()}%',
                  value: settings.bassBoost,
                  max: BoostSettings.maxBassBoost,
                  enabled: settings.equalizerEnabled,
                  onChanged: (v) =>
                      controller.update((s) => s.copyWith(bassBoost: v)),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _EffectSliderRow(
                  title: 'Surround sound',
                  subtitle:
                      'Widens the stereo image to simulate spatial depth.',
                  statusLabel: settings.virtualizer < 0.01
                      ? 'off'
                      : '${((settings.virtualizer / BoostSettings.maxVirtualizer) * 100).round()}%',
                  value: settings.virtualizer,
                  max: BoostSettings.maxVirtualizer,
                  enabled: settings.equalizerEnabled,
                  onChanged: (v) =>
                      controller.update((s) => s.copyWith(virtualizer: v)),
                ),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
                _EffectSliderRow(
                  title: 'Volume boost',
                  subtitle:
                      'Amplifies playback past unity. A look-ahead limiter prevents hard clipping; very high values may still distort.',
                  statusLabel: settings.volumeBoostDb < 0.05
                      ? 'off'
                      : '+${settings.volumeBoostDb.toStringAsFixed(0)} dB',
                  value: settings.volumeBoostDb.clamp(0, 12),
                  max: 12,
                  divisions: 12,
                  enabled: settings.equalizerEnabled,
                  onChanged: (v) =>
                      controller.update((s) => s.copyWith(volumeBoostDb: v)),
                ),
              ],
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

/// Oto Music's "Select headphones" AutoEq modal bottom sheet.
Future<void> showSelectHeadphonesSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => const _SelectHeadphonesSheetBody(),
  );
}

class _SelectHeadphonesSheetBody extends ConsumerStatefulWidget {
  const _SelectHeadphonesSheetBody();

  @override
  ConsumerState<_SelectHeadphonesSheetBody> createState() =>
      _SelectHeadphonesSheetBodyState();
}

class _SelectHeadphonesSheetBodyState
    extends ConsumerState<_SelectHeadphonesSheetBody> {
  String _query = '';
  String _category = 'All';

  bool _matchesCategory(AutoEqProfile profile) {
    if (_category == 'All') return true;
    final text = '${profile.name} ${profile.brand ?? ''}'.toLowerCase();
    return switch (_category) {
      'IEM' => text.contains('iem') ||
          text.contains('se215') ||
          text.contains('ie ') ||
          text.contains('aria') ||
          text.contains('blessing') ||
          text.contains('er2'),
      'Earbud' => text.contains('airpods') ||
          text.contains('buds') ||
          text.contains('wf-'),
      _ => !text.contains('iem') &&
          !text.contains('airpods') &&
          !text.contains('buds') &&
          !text.contains('wf-'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final current = builtInAutoEqProfiles
        .where((p) => p.id == settings.autoEqProfileId)
        .firstOrNull;
    final filtered = builtInAutoEqProfiles.where((profile) {
      if (!_matchesCategory(profile)) return false;
      final q = _query.trim().toLowerCase();
      if (q.isEmpty) return true;
      return profile.name.toLowerCase().contains(q) ||
          (profile.brand ?? '').toLowerCase().contains(q);
    }).toList();

    return SafeArea(
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.5,
        maxChildSize: 0.92,
        builder: (context, scrollController) => Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'AUTO EQ  ·  ${filtered.length} PROFILES  ·  ${current?.name.toUpperCase() ?? 'NOT SET'}',
                style: text.labelSmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Select\nheadphones',
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: 'Search brand or model',
                  filled: true,
                  fillColor: scheme.surfaceContainerLowest,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(28),
                    borderSide: BorderSide(
                      color: scheme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final cat in const ['All', 'Over-ear', 'IEM', 'Earbud'])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: _category == cat,
                          showCheckmark: false,
                          shape: const StadiumBorder(),
                          onSelected: (_) => setState(() => _category = cat),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Text(
                          'No matching headphone profiles',
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => Divider(
                          height: 1,
                          color: scheme.outlineVariant.withValues(alpha: 0.25),
                        ),
                        itemBuilder: (context, index) {
                          final item = filtered[index];
                          final isSelected = item.id == settings.autoEqProfileId;
                          return ListTile(
                            leading: Icon(
                              Icons.headphones_rounded,
                              color: isSelected
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                            title: Text(
                              item.name,
                              style: TextStyle(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              '${item.brand ?? 'AutoEq'} · Preamp ${item.preampDb.toStringAsFixed(1)} dB',
                            ),
                            trailing: isSelected
                                ? Icon(Icons.check_rounded, color: scheme.primary)
                                : null,
                            onTap: () {
                              ref.read(settingsProvider.notifier).update(
                                    (s) => s.copyWith(
                                      autoEqProfileId: item.id,
                                      equalizerEnabled: true,
                                    ),
                                  );
                              Navigator.pop(context);
                            },
                          );
                        },
                      ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EffectSliderRow extends StatelessWidget {
  const _EffectSliderRow({
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.value,
    required this.max,
    required this.enabled,
    required this.onChanged,
    this.divisions,
  });

  final String title;
  final String subtitle;
  final String statusLabel;
  final double value;
  final double max;
  final bool enabled;
  final ValueChanged<double> onChanged;
  final int? divisions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                statusLabel,
                style: text.bodyMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 8,
              activeTrackColor: scheme.primary,
              inactiveTrackColor: scheme.surfaceContainerHighest,
              thumbShape: _BarThumbShape(
                color: enabled ? scheme.primary : scheme.onSurfaceVariant,
              ),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: value.clamp(0, max),
              min: 0,
              max: max,
              divisions: divisions,
              onChanged: enabled ? onChanged : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _BarThumbShape extends SliderComponentShape {
  const _BarThumbShape({required this.color});

  final Color color;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(6, 26);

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
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 5, height: 24),
      const Radius.circular(3),
    );
    context.canvas.drawRRect(rect, Paint()..color = color);
  }
}

class _OtoCapsuleThumbShape extends SliderComponentShape {
  const _OtoCapsuleThumbShape({
    required this.fill,
    required this.border,
  });

  final Color fill;
  final Color border;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(24, 34);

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
      Rect.fromCenter(center: center, width: 22, height: 32),
      const Radius.circular(11),
    );
    canvas.drawRRect(rect, Paint()..color = fill);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = border.withValues(alpha: 0.7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );
  }
}

class _EqGridPainter extends CustomPainter {
  const _EqGridPainter({
    required this.lineColor,
    required this.labelColor,
  });

  final Color lineColor;
  final Color labelColor;

  @override
  void paint(Canvas canvas, Size size) {
    const labels = ['+12', '+6', '0', '-6', '-12'];
    final paint = Paint()
      ..color = lineColor
      ..strokeWidth = 1;

    for (var i = 0; i < labels.length; i++) {
      final y = 14 + (size.height - 28) * (i / (labels.length - 1));
      final tp = TextPainter(
        text: TextSpan(
          text: labels[i],
          style: TextStyle(color: labelColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(2, y - tp.height / 2));

      const dash = 4.0;
      const space = 4.0;
      var x = 28.0;
      while (x < size.width) {
        final next = (x + dash).clamp(0.0, size.width);
        canvas.drawLine(Offset(x, y), Offset(next, y), paint);
        x = next + space;
      }
    }
  }

  @override
  bool shouldRepaint(_EqGridPainter oldDelegate) =>
      oldDelegate.lineColor != lineColor || oldDelegate.labelColor != labelColor;
}

class _DashedHeadphonesBox extends StatelessWidget {
  const _DashedHeadphonesBox({
    required this.color,
    required this.iconColor,
  });

  final Color color;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedRectPainter(color: color, radius: 16),
      child: SizedBox(
        width: 52,
        height: 52,
        child: Icon(Icons.headphones_rounded, color: iconColor, size: 22),
      ),
    );
  }
}

class _DashedRectPainter extends CustomPainter {
  const _DashedRectPainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        final next = (d + 4).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(d, next), paint);
        d = next + 4;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedRectPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

class _AutoEqMiniCurvePainter extends CustomPainter {
  const _AutoEqMiniCurvePainter({
    required this.profile,
    required this.color,
    required this.gridColor,
  });

  final AutoEqProfile profile;
  final Color color;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    final midY = size.height / 2;
    canvas.drawLine(
      Offset(0, midY),
      Offset(size.width, midY),
      Paint()
        ..color = gridColor
        ..strokeWidth = 1,
    );
    final path = Path();
    const steps = 60;
    for (var i = 0; i <= steps; i++) {
      final t = i / steps;
      final hz = 20 * math.pow(1000, t).toDouble();
      final db = profile.responseDb(hz).clamp(-12.0, 12.0);
      final x = t * size.width;
      final y = midY - (db / 12.0) * (size.height * 0.42);
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(_AutoEqMiniCurvePainter oldDelegate) =>
      oldDelegate.profile.id != profile.id || oldDelegate.color != color;
}
