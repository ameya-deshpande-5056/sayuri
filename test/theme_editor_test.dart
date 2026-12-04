import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/theme/app_theme.dart';
import 'package:sayuri/core/theme/color_presets.dart';
import 'package:sayuri/features/settings/presentation/theme_editor_page.dart';

double _contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = la > lb ? la : lb;
  final darker = la > lb ? lb : la;
  return (lighter + 0.05) / (darker + 0.05);
}

ThemeData _theme(AppSettings settings, {Brightness brightness = Brightness.light}) =>
    buildSayuriTheme(
      settings: settings,
      dynamicScheme: null,
      brightness: brightness,
    );

AppSettings _hueSettings(int hue) => AppSettings(
      dynamicColor: false,
      accentPreset: AccentPreset.customHue,
      paletteHue: hue,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('custom Material You palette (G11)', () {
    test('the hue changes the generated scheme', () {
      final warm = _theme(_hueSettings(20)).colorScheme;
      final cool = _theme(_hueSettings(220)).colorScheme;
      expect(warm.primary, isNot(equals(cool.primary)));
      expect(warm.primaryContainer, isNot(equals(cool.primaryContainer)));
    });

    test('high contrast raises the surface/foreground ratio', () {
      final standard = _theme(
        _hueSettings(265).copyWith(paletteContrast: 0.0),
      ).colorScheme;
      final high = _theme(
        _hueSettings(265).copyWith(paletteContrast: 1.0),
      ).colorScheme;
      final standardRatio = _contrastRatio(standard.surface, standard.onSurface);
      final highRatio = _contrastRatio(high.surface, high.onSurface);
      expect(highRatio, greaterThanOrEqualTo(standardRatio));
      expect(highRatio, greaterThan(4.5));
    });

    test('the monochrome variant removes saturation', () {
      final tonal = _theme(
        _hueSettings(265).copyWith(paletteVariant: PaletteVariant.tonalSpot),
      ).colorScheme;
      final mono = _theme(
        _hueSettings(265).copyWith(paletteVariant: PaletteVariant.monochrome),
      ).colorScheme;
      final tonalSaturation = HSLColor.fromColor(tonal.primary).saturation;
      final monoSaturation = HSLColor.fromColor(mono.primary).saturation;
      expect(monoSaturation, lessThan(tonalSaturation));
      expect(monoSaturation, lessThan(0.1));
    });

    test('AMOLED still forces black dark surfaces', () {
      final dark = _theme(
        _hueSettings(265).copyWith(amoled: true),
        brightness: Brightness.dark,
      );
      expect(dark.colorScheme.surface, kAmoledBlack);
    });
  });

  group('palette settings persistence', () {
    test('round-trips hue, variant and contrast through JSON', () {
      final settings = AppSettings(
        accentPreset: AccentPreset.customHue,
        paletteHue: 142,
        paletteVariant: PaletteVariant.expressive,
        paletteContrast: 0.5,
      );
      final restored = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, Object?>,
      );
      expect(restored.paletteHue, 142);
      expect(restored.paletteVariant, PaletteVariant.expressive);
      expect(restored.paletteContrast, 0.5);
    });

    test('an old settings blob keeps the palette defaults', () {
      final restored = AppSettings.fromJson(const {'themeMode': 'dark'});
      expect(restored.paletteHue, isNull);
      expect(restored.paletteVariant, PaletteVariant.tonalSpot);
      expect(restored.paletteContrast, 0.0);
    });

    test('copyWith can clear the custom hue', () {
      final settings = _hueSettings(10);
      expect(settings.copyWith(clearPaletteHue: true).paletteHue, isNull);
    });
  });

  group('theme editor screen (G12)', () {
    late ProviderContainer container;

    Future<void> pumpEditor(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: _theme(container.read(settingsProvider)),
            home: const ThemeEditorPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows a live preview and writes contrast changes',
        (tester) async {
      await pumpEditor(tester);
      expect(find.text('Theme editor'), findsOneWidget);
      expect(find.text('Preview song'), findsOneWidget);

      final medium = find.text('Medium contrast');
      await tester.scrollUntilVisible(
        medium,
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(medium);
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).paletteContrast, 0.5);
      final prefs = container.read(sharedPreferencesProvider);
      final raw = prefs.getString('sayuri.settings.v1') ?? '';
      expect(raw, contains('"paletteContrast":0.5'));
    });

    testWidgets('selecting the custom hue preset reveals the hue slider',
        (tester) async {
      await pumpEditor(tester);
      expect(find.text('Palette hue'), findsNothing);

      await tester.tap(find.text('Custom hue'));
      await tester.pumpAndSettle();

      expect(container.read(settingsProvider).accentPreset,
          AccentPreset.customHue);
      expect(find.text('Palette hue'), findsOneWidget);
    });
  });
}
