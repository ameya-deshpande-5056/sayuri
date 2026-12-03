import 'package:flutter/material.dart';

/// Accent palette presets. Every preset is derived from a seed colour, so the
/// entire Material 3 palette stays coherent — no hand-picked foregrounds.
///
/// Oto Music (G11) ships custom Material You palettes (hue/contrast/rainbow/
/// fruit/mono); Sayuri has four fixed accents today. This closes the gap with
/// additional customisable palettes and tonal generation.
enum AccentPreset {
  hue('Hue', 'Follows the wallpaper seed colour', Color(0xFF7C6CF0)),
  vibrant('Vibrant', 'Saturated, high-energy accent', Color(0xFFE0477F)),
  monochrome('Monochrome', 'Grayscale, typography first', Color(0xFF54585E)),
  editorial('Editorial', 'Warm paper and ink', Color(0xFF9A6A3F)),
  /// A customisable hue-based palette with adjustable contrast (G11).
  customHue('Custom hue', 'Your hue, your contrast', Color(0xFF6C5CE7)),
  /// Warm fruit-toned palette (part of Oto's premium palette set).
  fruit('Fruit', 'Warm citrus and berry tones', Color(0xFFFF6B6B)),
  /// Rainbow-derived palette from the wallpaper (G11).
  rainbow('Rainbow', 'Multi-hue from your wallpaper', Color(0xFF7C6CF0));

  const AccentPreset(this.label, this.description, this.seed);

  final String label;
  final String description;
  final Color seed;

  /// Resolve the seed for a preset, using the wallpaper seed when available.
  Color resolveSeed({Color? wallpaperSeed}) {
    if (this == AccentPreset.hue || this == AccentPreset.rainbow) {
      return wallpaperSeed ?? seed;
    }
    return seed;
  }
}

/// Pure-black surfaces used by the AMOLED mode.
const Color kAmoledBlack = Color(0xFF000000);

/// Warm off-white used by the editorial light theme.
const Color kPaperBackground = Color(0xFFF7F3EE);
