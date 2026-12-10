/// Shared layout specification for Sayuri's seven now-playing widgets.
///
/// Both the in-app preview (`WidgetsPreviewPage`) and the Android `RemoteViews`
/// XML layouts (`android/app/src/main/res/layout/widget_*.xml` and
/// `sayuri_widget.xml`) follow these exact dimensions, corner radii, padding,
/// typography sizes, and transport control sets so preview and installed
/// widgets stay synchronized.
enum SayuriWidgetStyle {
  cardColored,
  md2,
  md3,
  md4,
  md5,
  textOnly,
  textWithImage,
}

class SayuriWidgetSpec {
  const SayuriWidgetSpec({
    required this.style,
    required this.id,
    required this.name,
    required this.sizeLabel,
    required this.description,
    required this.containerRadius,
    required this.artworkSize,
    required this.artworkRadius,
    required this.titleFontSize,
    required this.artistFontSize,
    required this.hasArtwork,
    required this.hasFavorite,
    required this.hasPrevNext,
    required this.transparentBackground,
  });

  final SayuriWidgetStyle style;
  final String id;
  final String name;
  final String sizeLabel;
  final String description;
  final double containerRadius;
  final double artworkSize;
  final double artworkRadius;
  final double titleFontSize;
  final double artistFontSize;
  final bool hasArtwork;
  final bool hasFavorite;
  final bool hasPrevNext;
  final bool transparentBackground;
}

const sayuriWidgetSpecs = <SayuriWidgetSpec>[
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.cardColored,
    id: 'card_colored',
    name: 'Card widget',
    sizeLabel: '4 × 1',
    description:
        'Square artwork on the left with dominant-colour panel and 4 controls on the right.',
    containerRadius: 0,
    artworkSize: 74,
    artworkRadius: 0,
    titleFontSize: 13,
    artistFontSize: 13,
    hasArtwork: true,
    hasFavorite: true,
    hasPrevNext: true,
    transparentBackground: false,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.md2,
    id: 'md2',
    name: 'Md2 widget',
    sizeLabel: '4 × 2',
    description:
        'Elevated card with rounded artwork and circular accent play button.',
    containerRadius: 12,
    artworkSize: 96,
    artworkRadius: 4,
    titleFontSize: 16,
    artistFontSize: 12,
    hasArtwork: true,
    hasFavorite: true,
    hasPrevNext: true,
    transparentBackground: false,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.md3,
    id: 'md3',
    name: 'MD3 widget',
    sizeLabel: '2 × 2',
    description:
        'Material You rounded container with circular cover and pill controls.',
    containerRadius: 24,
    artworkSize: 96,
    artworkRadius: 48,
    titleFontSize: 14,
    artistFontSize: 13,
    hasArtwork: true,
    hasFavorite: false,
    hasPrevNext: true,
    transparentBackground: false,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.md4,
    id: 'md4',
    name: 'MD4 Widget',
    sizeLabel: '4 × 1',
    description:
        'Compact Material You bar with favourite and wide pill play/pause actions.',
    containerRadius: 24,
    artworkSize: 72,
    artworkRadius: 18,
    titleFontSize: 15,
    artistFontSize: 13,
    hasArtwork: true,
    hasFavorite: true,
    hasPrevNext: false,
    transparentBackground: false,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.md5,
    id: 'md5',
    name: 'MD5 Widget',
    sizeLabel: '2 × 2',
    description:
        'Full-bleed album artwork with scrim and overlaid transport pills.',
    containerRadius: 16,
    artworkSize: 176,
    artworkRadius: 16,
    titleFontSize: 16,
    artistFontSize: 13,
    hasArtwork: true,
    hasFavorite: true,
    hasPrevNext: false,
    transparentBackground: false,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.textOnly,
    id: 'text_only',
    name: 'Text Widget',
    sizeLabel: '3 × 1',
    description:
        'Transparent background with centred title, artist, and transport row.',
    containerRadius: 0,
    artworkSize: 0,
    artworkRadius: 0,
    titleFontSize: 20,
    artistFontSize: 14,
    hasArtwork: false,
    hasFavorite: false,
    hasPrevNext: true,
    transparentBackground: true,
  ),
  SayuriWidgetSpec(
    style: SayuriWidgetStyle.textWithImage,
    id: 'text_with_image',
    name: 'Text Widget with Image',
    sizeLabel: '3 × 2',
    description:
        'Centred rounded cover art above transparent text and controls.',
    containerRadius: 0,
    artworkSize: 74,
    artworkRadius: 4,
    titleFontSize: 20,
    artistFontSize: 14,
    hasArtwork: true,
    hasFavorite: false,
    hasPrevNext: true,
    transparentBackground: true,
  ),
];
