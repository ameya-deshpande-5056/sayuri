import 'package:flutter/material.dart';

import '../settings/app_settings.dart';
import 'color_presets.dart';

/// Builds the Material 3 theme from the user's settings and the wallpaper seed.
ThemeData buildSayuriTheme({
  required AppSettings settings,
  required ColorScheme? dynamicScheme,
  required Brightness brightness,
}) {
  final editorial = settings.accentPreset == AccentPreset.editorial;
  final seed = _paletteSeed(settings, wallpaperSeed: dynamicScheme?.primary);
  // A wallpaper scheme already carries Material You's own tonal mapping; a
  // custom palette (G11) is generated here from the hue, variant and contrast.
  final scheme = dynamicScheme != null
      ? dynamicScheme.copyWith(brightness: brightness)
      : ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
          dynamicSchemeVariant: settings.paletteVariant.scheme,
          contrastLevel: settings.paletteContrast.clamp(0.0, 1.0),
        );

  var finalScheme = scheme;
  if (settings.amoled && brightness == Brightness.dark) {
    finalScheme = scheme.copyWith(
      surface: kAmoledBlack,
      surfaceContainerLowest: kAmoledBlack,
      surfaceContainerLow: kAmoledBlack,
      surfaceContainer: const Color(0xFF0A0A0A),
      surfaceContainerHigh: const Color(0xFF121212),
      surfaceContainerHighest: const Color(0xFF1A1A1A),
      surfaceDim: kAmoledBlack,
    );
  } else if (editorial && brightness == Brightness.light) {
    finalScheme = scheme.copyWith(surface: kPaperBackground);
  }

  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: finalScheme,
    splashFactory: InkSparkle.splashFactory,
    visualDensity: VisualDensity.standard,
  );

  return base.copyWith(
    scaffoldBackgroundColor: finalScheme.surface,
    textTheme: _textTheme(base.textTheme, editorial: editorial),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: finalScheme.surfaceContainer,
      elevation: 0,
      height: 68,
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
      indicatorColor: finalScheme.secondaryContainer,
    ),
    navigationDrawerTheme: NavigationDrawerThemeData(
      backgroundColor: finalScheme.surfaceContainerLow,
      indicatorColor: finalScheme.secondaryContainer,
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: finalScheme.surfaceContainerLow,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    listTileTheme: const ListTileThemeData(
      contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      minVerticalPadding: 10,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: finalScheme.surfaceContainerHigh,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      labelStyle: base.textTheme.labelLarge,
    ),
    dividerTheme: DividerThemeData(
      color: finalScheme.outlineVariant.withValues(alpha: 0.5),
      space: 1,
      thickness: 1,
    ),
    sliderTheme: SliderThemeData(
      trackHeight: 3,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: finalScheme.surfaceContainerLow,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: finalScheme.surfaceContainerLow,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}

/// Resolves the seed colour for a palette.
///
/// [AccentPreset.customHue] turns the stored hue into a seed, so the whole
/// scheme is generated from one value the user can drag.
Color _paletteSeed(AppSettings settings, {Color? wallpaperSeed}) {
  if (settings.accentPreset == AccentPreset.customHue &&
      settings.paletteHue != null) {
    return HSLColor.fromAHSL(1, settings.paletteHue!.toDouble() % 360, 0.6, 0.5)
        .toColor();
  }
  return settings.accentPreset.resolveSeed(wallpaperSeed: wallpaperSeed);
}

extension PaletteVariantScheme on PaletteVariant {
  DynamicSchemeVariant get scheme => switch (this) {
        PaletteVariant.tonalSpot => DynamicSchemeVariant.tonalSpot,
        PaletteVariant.vibrant => DynamicSchemeVariant.vibrant,
        PaletteVariant.expressive => DynamicSchemeVariant.expressive,
        PaletteVariant.fidelity => DynamicSchemeVariant.fidelity,
        PaletteVariant.content => DynamicSchemeVariant.content,
        PaletteVariant.neutral => DynamicSchemeVariant.neutral,
        PaletteVariant.monochrome => DynamicSchemeVariant.monochrome,
        PaletteVariant.rainbow => DynamicSchemeVariant.rainbow,
        PaletteVariant.fruitSalad => DynamicSchemeVariant.fruitSalad,
      };
}

TextTheme _textTheme(TextTheme base, {required bool editorial}) {
  final family = editorial ? 'serif' : null;
  TextStyle? style(TextStyle? s, {double spacing = 0}) => s?.copyWith(
        fontFamily: family,
        letterSpacing: spacing,
      );
  return base.copyWith(
    displayLarge: style(base.displayLarge, spacing: -1.4)
        ?.copyWith(fontWeight: FontWeight.w700),
    displayMedium: style(base.displayMedium, spacing: -1.0)
        ?.copyWith(fontWeight: FontWeight.w700),
    displaySmall: style(base.displaySmall, spacing: -0.6)
        ?.copyWith(fontWeight: FontWeight.w700),
    headlineMedium: style(base.headlineMedium, spacing: -0.4)
        ?.copyWith(fontWeight: FontWeight.w700),
    headlineSmall: style(base.headlineSmall, spacing: -0.2)
        ?.copyWith(fontWeight: FontWeight.w700),
    titleLarge: style(base.titleLarge, spacing: -0.2)
        ?.copyWith(fontWeight: FontWeight.w700),
    titleMedium: style(base.titleMedium)?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: style(base.labelLarge)?.copyWith(fontWeight: FontWeight.w600),
  );
}
