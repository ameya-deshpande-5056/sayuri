import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/widgets/common.dart';
import '../../player/data/player_controller.dart';
import '../data/widget_specs.dart';

/// Interactive preview and Android launcher-pinning screen for all 7 home
/// screen widget styles.
class WidgetsPreviewPage extends ConsumerWidget {
  const WidgetsPreviewPage({super.key});

  static const routeName = '/widgets-preview';
  static const _channel = MethodChannel('com.sayuri/playback');

  Future<void> _pinWidget(BuildContext context, SayuriWidgetSpec spec) async {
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
          for (final spec in sayuriWidgetSpecs)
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

  final SayuriWidgetSpec spec;
  final String title;
  final String artist;
  final String? artworkPath;
  final bool playing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final playIcon = playing ? Icons.pause_rounded : Icons.play_arrow_rounded;

    switch (spec.style) {
      case SayuriWidgetStyle.cardColored:
        final bg = scheme.primaryContainer;
        final fg = scheme.onPrimaryContainer;
        return ClipRRect(
          borderRadius: BorderRadius.circular(spec.containerRadius),
          child: SizedBox(
            height: spec.artworkSize,
            child: Row(
              children: [
                AlbumArtwork(
                  path: artworkPath,
                  label: title,
                  size: spec.artworkSize,
                  borderRadius: spec.artworkRadius,
                ),
                Expanded(
                  child: Container(
                    color: bg,
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 2),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg,
                                  fontSize: spec.titleFontSize,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: fg.withValues(alpha: 0.75),
                                  fontSize: spec.artistFontSize,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            Icon(Icons.favorite_border_rounded, size: 20, color: fg),
                            Icon(Icons.skip_previous_rounded, size: 22, color: fg),
                            Icon(playIcon, size: 24, color: fg),
                            Icon(Icons.skip_next_rounded, size: 22, color: fg),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

      case SayuriWidgetStyle.md2:
        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(spec.containerRadius),
          ),
          child: Row(
            children: [
              AlbumArtwork(
                path: artworkPath,
                label: title,
                size: spec.artworkSize,
                borderRadius: spec.artworkRadius,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: spec.titleFontSize,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: spec.artistFontSize,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.favorite_border_rounded,
                            size: 20, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 14),
                        Icon(Icons.skip_previous_rounded,
                            size: 22, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 10),
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: scheme.primary,
                          child: Icon(playIcon, color: scheme.onPrimary, size: 22),
                        ),
                        const SizedBox(width: 10),
                        Icon(Icons.skip_next_rounded,
                            size: 22, color: scheme.onSurfaceVariant),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );

      case SayuriWidgetStyle.md3:
        return Center(
          child: Container(
            width: 196,
            padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(spec.containerRadius),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AlbumArtwork(
                  path: artworkPath,
                  label: title,
                  size: spec.artworkSize,
                  borderRadius: spec.artworkRadius,
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: spec.titleFontSize,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                Text(
                  artist,
                  maxLines: 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: spec.artistFontSize,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: scheme.secondaryContainer,
                      child: Icon(Icons.skip_previous_rounded,
                          size: 20, color: scheme.onSecondaryContainer),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        height: 48,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Icon(playIcon, color: scheme.onPrimary, size: 22),
                      ),
                    ),
                    const SizedBox(width: 10),
                    CircleAvatar(
                      radius: 19,
                      backgroundColor: scheme.secondaryContainer,
                      child: Icon(Icons.skip_next_rounded,
                          size: 20, color: scheme.onSecondaryContainer),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );

      case SayuriWidgetStyle.md4:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(spec.containerRadius),
          ),
          child: Row(
            children: [
              AlbumArtwork(
                path: artworkPath,
                label: title,
                size: spec.artworkSize,
                borderRadius: spec.artworkRadius,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: spec.titleFontSize,
                        fontWeight: FontWeight.w700,
                        color: scheme.onSurface,
                      ),
                    ),
                    Text(
                      artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: spec.artistFontSize,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 44,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(Icons.favorite_border_rounded,
                    color: scheme.onSecondaryContainer, size: 20),
              ),
              const SizedBox(width: 8),
              Container(
                width: 72,
                height: 56,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Icon(playIcon, color: scheme.onPrimary, size: 24),
              ),
            ],
          ),
        );

      case SayuriWidgetStyle.md5:
        return Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(spec.containerRadius),
            child: SizedBox(
              width: spec.artworkSize,
              height: spec.artworkSize,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AlbumArtwork(
                    path: artworkPath,
                    label: title,
                    size: spec.artworkSize,
                    borderRadius: spec.artworkRadius,
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.28),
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
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: spec.titleFontSize,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: spec.artistFontSize,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 36,
                                decoration: BoxDecoration(
                                  color: scheme.primary,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Icon(playIcon,
                                    color: scheme.onPrimary, size: 20),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(Icons.favorite_border_rounded,
                                  color: scheme.onSecondaryContainer, size: 18),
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

      case SayuriWidgetStyle.textOnly:
      case SayuriWidgetStyle.textWithImage:
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: scheme.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (spec.hasArtwork) ...[
                AlbumArtwork(
                  path: artworkPath,
                  label: title,
                  size: spec.artworkSize,
                  borderRadius: spec.artworkRadius,
                ),
                const SizedBox(height: 8),
              ],
              Text(
                title,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: spec.titleFontSize,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                artist,
                maxLines: 1,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: spec.artistFontSize,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.skip_previous_rounded,
                      size: 24, color: scheme.onSurface),
                  const SizedBox(width: 20),
                  Icon(playIcon, size: 28, color: scheme.onSurface),
                  const SizedBox(width: 20),
                  Icon(Icons.skip_next_rounded,
                      size: 24, color: scheme.onSurface),
                ],
              ),
            ],
          ),
        );
    }
  }
}
