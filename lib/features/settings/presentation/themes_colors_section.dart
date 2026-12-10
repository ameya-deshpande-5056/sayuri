import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/color_presets.dart';

enum _PaletteTab {
  otoCustom('Oto Custom', PaletteVariant.expressive),
  hue('Hue', PaletteVariant.tonalSpot),
  vibrant('Vibrant', PaletteVariant.vibrant),
  content('Content', PaletteVariant.content),
  rainbow('Rainbow', PaletteVariant.rainbow),
  fruitSalad('Fruit Salad', PaletteVariant.fruitSalad),
  mono('Mono', PaletteVariant.monochrome);

  const _PaletteTab(this.label, this.variant);
  final String label;
  final PaletteVariant variant;
}

/// Oto Music's "Themes & Colors" sub-settings screen (`ThemeFragment`).
class ThemesColorsBody extends ConsumerStatefulWidget {
  const ThemesColorsBody({super.key});

  @override
  ConsumerState<ThemesColorsBody> createState() => _ThemesColorsBodyState();
}

class _ThemesColorsBodyState extends ConsumerState<ThemesColorsBody> {
  late _PaletteTab _tab;

  static const _standardHues = <int>[
    340, 15, 38, 55, 82, 130, 168, 195, 222, 255, 285, 315,
  ];

  static const _fruitHues = <int>[
    270, 305, 340, 15, 38, 58, 88, 135, 170, 198, 225, 252,
  ];

  @override
  void initState() {
    super.initState();
    final variant = ref.read(settingsProvider).paletteVariant;
    _tab = _PaletteTab.values.firstWhere(
      (t) => t.variant == variant,
      orElse: () => _PaletteTab.otoCustom,
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    final text = Theme.of(context).textTheme;

    void update(AppSettings Function(AppSettings) transform) =>
        controller.update(transform);

    Widget groupHeader(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            title,
            style: text.labelMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        );

    Widget groupCard(List<Widget> rows) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                rows[i],
              ],
            ],
          ),
        );

    final hues = switch (_tab) {
      _PaletteTab.fruitSalad => _fruitHues,
      _PaletteTab.mono => const <int>[0],
      _ => _standardHues,
    };

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Themes & Colors',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            'How the app looks. Pick the brightness, then choose a palette '
            'that flavours every surface.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupHeader('APPEARANCE'),
        groupCard([
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'App theme',
                  style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  'Follow the system, or pin to light or dark.',
                  style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    children: [
                      for (final mode in const [
                        (ThemeMode.light, 'Light'),
                        (ThemeMode.dark, 'Dark'),
                        (ThemeMode.system, 'System'),
                      ])
                        Expanded(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () =>
                                update((s) => s.copyWith(themeMode: mode.$1)),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                color: settings.themeMode == mode.$1
                                    ? scheme.secondaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                mode.$2,
                                style: text.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: settings.themeMode == mode.$1
                                      ? scheme.onSecondaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Use system Material You',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              "Match the colours from your phone's wallpaper. Turn off to pick a curated palette below.",
            ),
            value: settings.dynamicColor,
            onChanged: (value) =>
                update((s) => s.copyWith(dynamicColor: value)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Use extra dark colors',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Use darker colors for small battery savings on AMOLED screens.',
            ),
            value: settings.amoled,
            onChanged: (value) => update((s) => s.copyWith(amoled: value)),
          ),
        ]),
        groupHeader('CUSTOM PALETTE'),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.fromLTRB(14, 16, 14, 18),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final tab in _PaletteTab.values)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setState(() => _tab = tab),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: _tab == tab
                                    ? scheme.secondaryContainer
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(
                                tab.label,
                                style: text.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: _tab == tab
                                      ? scheme.onSecondaryContainer
                                      : scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (_tab == _PaletteTab.mono)
                Center(
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: _PaletteSwatch(
                      hue: 0,
                      variant: PaletteVariant.monochrome,
                      brightness: brightness,
                      selected: !settings.dynamicColor &&
                          settings.paletteVariant == PaletteVariant.monochrome,
                      onTap: () => update(
                        (s) => s.copyWith(
                          dynamicColor: false,
                          paletteHue: 0,
                          paletteVariant: PaletteVariant.monochrome,
                          accentPreset: AccentPreset.monochrome,
                        ),
                      ),
                    ),
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: hues.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 4,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1,
                  ),
                  itemBuilder: (context, index) {
                    final hue = hues[index];
                    final selected = !settings.dynamicColor &&
                        settings.paletteVariant == _tab.variant &&
                        settings.paletteHue == hue;
                    return _PaletteSwatch(
                      hue: hue,
                      variant: _tab.variant,
                      brightness: brightness,
                      selected: selected,
                      onTap: () => update(
                        (s) => s.copyWith(
                          dynamicColor: false,
                          paletteHue: hue,
                          paletteVariant: _tab.variant,
                          accentPreset: AccentPreset.customHue,
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
        groupHeader('MORE'),
        groupCard([
          ListTile(
            leading: const Icon(Icons.palette_rounded),
            title: const Text('Theme editor'),
            subtitle: const Text('Preview palettes, contrast and layout live'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/theme-editor'),
          ),
          ListTile(
            leading: const Icon(Icons.language_rounded),
            title: const Text('Language'),
            subtitle: Text(
              settings.localeCode.isEmpty
                  ? 'Follow the system'
                  : settings.localeCode,
            ),
            trailing: DropdownButton<String>(
              value: settings.localeCode,
              underline: const SizedBox.shrink(),
              items: const [
                DropdownMenuItem(value: '', child: Text('System')),
                DropdownMenuItem(value: 'en', child: Text('English')),
                DropdownMenuItem(value: 'hi', child: Text('हिन्दी')),
                DropdownMenuItem(value: 'es', child: Text('Español')),
              ],
              onChanged: (value) =>
                  update((s) => s.copyWith(localeCode: value ?? '')),
            ),
          ),
        ]),
      ],
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.hue,
    required this.variant,
    required this.brightness,
    required this.selected,
    required this.onTap,
  });

  final int hue;
  final PaletteVariant variant;
  final Brightness brightness;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final seed = variant == PaletteVariant.monochrome
        ? const Color(0xFF888888)
        : HSLColor.fromAHSL(1.0, hue.toDouble(), 0.72, 0.55).toColor();
    final preview = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
      dynamicSchemeVariant: variant.scheme,
    );

    return Material(
      key: ValueKey('swatch-${variant.name}-$hue'),
      color: preview.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: selected
                ? Border.all(color: preview.primary, width: 2.5)
                : null,
          ),
          padding: const EdgeInsets.all(12),
          child: CustomPaint(
            painter: _PaletteDonutPainter(
              topColor: preview.primary,
              bottomColor: variant == PaletteVariant.monochrome
                  ? preview.secondary
                  : preview.tertiary,
              centerColor: preview.primaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteDonutPainter extends CustomPainter {
  const _PaletteDonutPainter({
    required this.topColor,
    required this.bottomColor,
    required this.centerColor,
  });

  final Color topColor;
  final Color bottomColor;
  final Color centerColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = math.min(size.width, size.height) / 2;
    final rect = Rect.fromCircle(center: center, radius: outerRadius);

    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      true,
      Paint()..color = topColor,
    );
    canvas.drawArc(
      rect,
      0,
      math.pi,
      true,
      Paint()..color = bottomColor,
    );
    canvas.drawCircle(
      center,
      outerRadius * 0.52,
      Paint()..color = centerColor,
    );
  }

  @override
  bool shouldRepaint(_PaletteDonutPainter oldDelegate) =>
      oldDelegate.topColor != topColor ||
      oldDelegate.bottomColor != bottomColor ||
      oldDelegate.centerColor != centerColor;
}
