import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/common.dart';
import '../../player/data/player_controller.dart';

class _WidgetSpec {
  const _WidgetSpec(this.id, this.name, this.sizeLabel, this.description);
  final String id;
  final String name;
  final String sizeLabel;
  final String description;
}

const _widgetSpecs = <_WidgetSpec>[
  _WidgetSpec(
    'card_colored',
    'Card widget',
    '4 × 1',
    'Square artwork on the left with colour-matched controls on the right.',
  ),
  _WidgetSpec(
    'md2',
    'Md2 widget',
    '4 × 2',
    'Elevated card with rounded artwork and circular accent play button.',
  ),
  _WidgetSpec(
    'md3',
    'MD3 widget',
    '2 × 2',
    'Material You rounded container with circular cover and pill controls.',
  ),
  _WidgetSpec(
    'md4',
    'MD4 Widget',
    '4 × 1',
    'Compact Material You bar with favourite and play/pause actions.',
  ),
  _WidgetSpec(
    'md5',
    'MD5 Widget',
    '2 × 2',
    'Full-bleed album artwork with scrim and overlaid transport pills.',
  ),
  _WidgetSpec(
    'text_only',
    'Text Widget',
    '3 × 1',
    'Transparent background with crisp title, artist, and transport row.',
  ),
  _WidgetSpec(
    'text_with_image',
    'Text Widget with Image',
    '3 × 2',
    'Centered rounded cover art above transparent text and controls.',
  ),
];

/// Interactive preview and Android launcher-pinning screen for all 7 home
/// screen widget styles.
class WidgetsPreviewPage extends ConsumerWidget {
  const WidgetsPreviewPage({super.key});

  static const routeName = '/widgets-preview';
  static const _channel = MethodChannel('com.sayuri/playback');

  Future<void> _pinWidget(BuildContext context, _WidgetSpec spec) async {
    if (!Platform.isAndroid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Home screen widget pinning is only supported on Android 8.0+.',
          ),
        ),
      );
      return;
    }
    try {
      final supported =
          await _channel.invokeMethod<bool>('requestPinWidget', {'style': spec.id});
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            supported == true
                ? 'Requested launcher to pin ${spec.name}.'
                : 'Your launcher does not support automatic widget pinning.',
          ),
        ),
      );
    } on MissingPluginException {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Add "${spec.name}" from your Android launcher widget picker.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerControllerProvider);
    final song = state.current;
    final title = song?.title ?? 'Midnight City';
    final artist = song?.displayArtist ?? 'Sayuri Sample';
    final artworkPath = song?.artworkPath;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Home screen widgets')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          if (!Platform.isAndroid)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                color: scheme.surfaceContainerHigh,
                child: const ListTile(
                  leading: Icon(Icons.widgets_outlined),
                  title: Text('Cross-platform preview'),
                  subtitle: Text(
                    'These 7 styles match Sayuri’s Android AppWidgets. '
                    'Launcher pinning is available on Android.',
                  ),
                ),
              ),
            ),
          for (final spec in _widgetSpecs)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${spec.name} · ${spec.sizeLabel}',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  spec.description,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: () => _pinWidget(context, spec),
                            icon: const Icon(Icons.add_to_home_screen_rounded,
                                size: 18),
                            label: const Text('Pin'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _WidgetMockPreview(
                        spec: spec,
                        title: title,
                        artist: artist,
                        artworkPath: artworkPath,
                        playing: state.playing,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WidgetMockPreview extends StatelessWidget {
  const _WidgetMockPreview({
    required this.spec,
    required this.title,
    required this.artist,
    required this.artworkPath,
    required this.playing,
  });

  final _WidgetSpec spec;
  final String title;
  final String artist;
  final String? artworkPath;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final playIcon =
        playing ? Icons.pause_rounded : Icons.play_arrow_rounded;

    if (spec.id == 'md5') {
      return Center(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            width: 170,
            height: 170,
            child: Stack(
              fit: StackFit.expand,
              children: [
                AlbumArtwork(
                  path: artworkPath,
                  label: title,
                  size: 170,
                  borderRadius: 18,
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.35),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: scheme.primary,
                            child: Icon(playIcon, color: scheme.onPrimary),
                          ),
                          const Icon(
                            Icons.favorite_border_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isTransparent =
        spec.id == 'text_only' || spec.id == 'text_with_image';
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isTransparent
            ? scheme.surfaceContainerHighest.withValues(alpha: 0.4)
            : (spec.id == 'card_colored'
                ? scheme.primaryContainer
                : scheme.surfaceContainerHigh),
        borderRadius: BorderRadius.circular(spec.id == 'md2' ? 10 : 22),
      ),
      child: Row(
        children: [
          if (spec.id != 'text_only') ...[
            AlbumArtwork(
              path: artworkPath,
              label: title,
              size: 58,
              borderRadius: spec.id == 'md3' ? 29 : 14,
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
                Text(
                  artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const Icon(Icons.skip_previous_rounded, size: 22),
          const SizedBox(width: 4),
          CircleAvatar(
            radius: 18,
            backgroundColor: scheme.primary,
            child: Icon(playIcon, color: scheme.onPrimary, size: 20),
          ),
          const SizedBox(width: 4),
          const Icon(Icons.skip_next_rounded, size: 22),
        ],
      ),
    );
  }
}
