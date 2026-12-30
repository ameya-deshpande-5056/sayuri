import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../data/player_controller.dart';
import 'player_sheet.dart';

/// The persistent mini player docked above the bottom navigation bar.
class MiniPlayer extends ConsumerWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(
      playerControllerProvider.select(
        (s) => (current: s.current, playing: s.playing, buffering: s.buffering),
      ),
    );
    final controller = ref.read(playerControllerProvider.notifier);
    final song = snapshot.current;
    final playing = snapshot.playing;
    final buffering = snapshot.buffering;
    final scheme = Theme.of(context).colorScheme;
    // Optional transport buttons in the collapsed player (G39).
    final extraControls =
        ref.watch(settingsProvider.select((s) => s.miniPlayerExtraControls));
    final visible = song != null;

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      child: visible
          ? Material(
              color: scheme.surfaceContainerHigh,
              child: InkWell(
                onTap: () => showPlayerSheet(context),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const _MiniProgressBar(),
                    GestureDetector(
                      onHorizontalDragEnd: (details) {
                        final velocity = details.primaryVelocity ?? 0;
                        if (velocity < -180) {
                          controller.skipToNext();
                        } else if (velocity > 180) {
                          controller.skipToPrevious(restartIfNearStart: false);
                        }
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                        child: Row(
                          children: [
                            Hero(
                              tag: 'now-playing-art',
                              child: AlbumArtwork(
                                path: song.artworkPath,
                                label: song.displayAlbum,
                                size: 44,
                                borderRadius: 10,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  MarqueeText(
                                    song.title,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  MarqueeText(
                                    song.displayArtist,
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                            // Oto's `showExtraControls` adds previous *and*
                            // forward; without it the mini player only has the
                            // play/pause button.
                            if (extraControls)
                              IconButton(
                                tooltip: 'Previous',
                                onPressed: controller.skipToPrevious,
                                icon: const Icon(Icons.skip_previous_rounded),
                              ),
                            IconButton(
                              tooltip: playing ? 'Pause' : 'Play',
                              onPressed: controller.toggle,
                              icon: buffering
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2),
                                    )
                                  : Icon(
                                      playing
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                    ),
                            ),
                            if (extraControls)
                              IconButton(
                                tooltip: 'Next',
                                onPressed: controller.skipToNext,
                                icon: const Icon(Icons.skip_next_rounded),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Isolated progress bar so 250 ms position ticks only repaint this 2 px strip.
class _MiniProgressBar extends ConsumerWidget {
  const _MiniProgressBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final progress = ref.watch(
      playerControllerProvider.select((s) => s.progress),
    );
    return LinearProgressIndicator(
      value: progress,
      minHeight: 2,
      backgroundColor: Colors.transparent,
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

/// Opens the expanded now-playing sheet with a shared album-art transition.
Future<void> showPlayerSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    builder: (_) => const PlayerSheet(),
  );
}
