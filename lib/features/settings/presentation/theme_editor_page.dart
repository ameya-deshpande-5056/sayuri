import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/color_presets.dart';
import '../../../core/widgets/common.dart';
import '../../player/presentation/player_sheet.dart';

/// A live theme editor (G12): palette, contrast, surfaces and layout in one
/// screen with a preview that uses the real theme, so the choice is visible
/// before it is made.
class ThemeEditorPage extends ConsumerWidget {
  const ThemeEditorPage({super.key});

  static const routeName = '/theme-editor';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.watch(settingsProvider.notifier);
    void update(AppSettings Function(AppSettings) transform) =>
        controller.update(transform);

    return Scaffold(
      appBar: AppBar(title: const Text('Theme editor')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _ThemePreview(),
          ),
          const _GroupHeader('Mode'),
          SegmentedPills<ThemeMode>(
            values: ThemeMode.values,
            selected: settings.themeMode,
            labelBuilder: (mode) => switch (mode) {
              ThemeMode.system => 'System',
              ThemeMode.light => 'Light',
              ThemeMode.dark => 'Dark',
            },
            onSelected: (mode) => update((s) => s.copyWith(themeMode: mode)),
          ),
          const _GroupHeader('Palette'),
          SwitchListTile(
            title: const Text('Follow the wallpaper'),
            subtitle: const Text(
              'Use the Material You colour extracted from your wallpaper '
              'instead of a custom palette',
            ),
            value: settings.dynamicColor,
            onChanged: (value) =>
                update((s) => s.copyWith(dynamicColor: value)),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final preset in AccentPreset.values)
                  ChoiceChip(
                    selected: settings.accentPreset == preset,
                    showCheckmark: false,
                    label: Text(preset.label),
                    onSelected: (_) =>
                        update((s) => s.copyWith(accentPreset: preset)),
                  ),
              ],
            ),
          ),
          if (settings.accentPreset == AccentPreset.customHue)
            ListTile(
              title: const Text('Palette hue'),
              subtitle: Text('${settings.paletteHue ?? 265}°'),
              trailing: SizedBox(
                width: 200,
                child: Slider(
                  value: (settings.paletteHue ?? 265).toDouble().clamp(0, 359),
                  min: 0,
                  max: 359,
                  divisions: 359,
                  onChanged: (value) => update(
                    (s) => s.copyWith(paletteHue: value.round()),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DropdownButtonFormField<PaletteVariant>(
              initialValue: settings.paletteVariant,
              decoration: const InputDecoration(
                labelText: 'Tonal variant',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
              ),
              items: [
                for (final variant in PaletteVariant.values)
                  DropdownMenuItem(
                    value: variant,
                    child: Text(variant.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) {
                  update((s) => s.copyWith(paletteVariant: value));
                }
              },
            ),
          ),
          const SizedBox(height: 12),
          SegmentedPills<double>(
            values: const [0.0, 0.5, 1.0],
            selected: settings.paletteContrast.clamp(0.0, 1.0),
            labelBuilder: (level) => switch (level) {
              0.0 => 'Standard contrast',
              0.5 => 'Medium contrast',
              _ => 'High contrast',
            },
            onSelected: (level) =>
                update((s) => s.copyWith(paletteContrast: level)),
          ),
          const _GroupHeader('Surfaces'),
          SwitchListTile(
            title: const Text('AMOLED black'),
            subtitle: const Text('Pure black surfaces in dark mode'),
            value: settings.amoled,
            onChanged: (value) => update((s) => s.copyWith(amoled: value)),
          ),
          const _GroupHeader('Layout'),
          ListTile(
            title: const Text('Grid size'),
            subtitle: Text('${settings.gridCount} columns'),
            trailing: SizedBox(
              width: 180,
              child: Slider(
                value: settings.gridCount.toDouble().clamp(2, 5),
                min: 2,
                max: 5,
                divisions: 3,
                label: '${settings.gridCount}',
                onChanged: (value) =>
                    update((s) => s.copyWith(gridCount: value.round())),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: DropdownButtonFormField<String>(
              initialValue: settings.nowPlayingTheme,
              decoration: const InputDecoration(
                labelText: 'Now playing theme',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
              ),
              items: [
                for (final theme in nowPlayingThemes)
                  DropdownMenuItem(value: theme.$1, child: Text(theme.$2)),
              ],
              onChanged: (value) {
                if (value != null) {
                  update((s) => s.copyWith(nowPlayingTheme: value));
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// A small preview that uses the real, current [Theme], so every palette change
/// is visible immediately.
class _ThemePreview extends StatelessWidget {
  const _ThemePreview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant, width: 0.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  gradient: LinearGradient(
                    colors: [scheme.primary, scheme.tertiary],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Icon(Icons.music_note_rounded, color: scheme.onPrimary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preview song',
                      style: theme.textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Preview artist · Preview album',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                onPressed: null,
                icon: const Icon(Icons.play_arrow_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: 0.42,
              minHeight: 6,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              Chip(label: const Text('Chip')),
              FilledButton(onPressed: null, child: const Text('Action')),
              OutlinedButton(onPressed: null, child: const Text('Outline')),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
