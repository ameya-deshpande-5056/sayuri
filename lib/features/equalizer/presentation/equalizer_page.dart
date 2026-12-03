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
          const _Header('Bass boost'),
          Slider(
            value: settings.bassBoost.clamp(0, BoostSettings.maxBassBoost),
            max: BoostSettings.maxBassBoost,
            divisions: 20,
            label: '${settings.bassBoost.round()}',
            onChanged: (value) =>
                controller.update((s) => s.copyWith(bassBoost: value)),
          ),
          const _Header('Virtualizer'),
          Slider(
            value: settings.virtualizer.clamp(0, BoostSettings.maxVirtualizer),
            max: BoostSettings.maxVirtualizer,
            divisions: 20,
            label: '${settings.virtualizer.round()}',
            onChanged: (value) =>
                controller.update((s) => s.copyWith(virtualizer: value)),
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
