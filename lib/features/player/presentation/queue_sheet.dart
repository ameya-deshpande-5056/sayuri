import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../data/player_controller.dart';
import '../data/queue.dart';

/// The queue sheet nested inside the player sheet.
class QueueSheet extends ConsumerWidget {
  const QueueSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final queue = state.queue;
    final currentIndex = queue.index;
    final songs = queue.songs;

    return DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.96,
      expand: false,
      builder: (context, scrollController) {
        return Material(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Queue',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            '${songs.length} tracks · ${formatTotalDuration(
                              songs.fold<Duration>(
                                Duration.zero,
                                (total, song) => total + song.duration,
                              ),
                            )}',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: songs.isEmpty
                    ? const EmptyState(
                        icon: Icons.queue_music_rounded,
                        title: 'The queue is empty',
                        message: 'Play a song to fill it up.',
                      )
                    : ReorderableListView.builder(
                        scrollController: scrollController,
                        buildDefaultDragHandles: false,
                        itemCount: songs.length,
                        onReorder: (oldIndex, newIndex) {
                          final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
                          controller.reorderUpcoming(oldIndex, target);
                        },
                        itemBuilder: (context, index) {
                          final song = songs[index];
                          final isCurrent = index == currentIndex;
                          final upcomingOffset = index - currentIndex;
                          return Dismissible(
                            key: ValueKey('queue-${song.id}-$index'),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              color: scheme.errorContainer,
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.symmetric(horizontal: 24),
                              child: Icon(Icons.delete_outline_rounded, color: scheme.onErrorContainer),
                            ),
                            onDismissed: (_) => controller.removeFromQueue(index),
                            child: ReorderableDragStartListener(
                              index: index,
                              child: Container(
                                margin: isCurrent
                                    ? const EdgeInsets.symmetric(horizontal: 10, vertical: 2)
                                    : EdgeInsets.zero,
                                decoration: isCurrent
                                    ? BoxDecoration(
                                        borderRadius: BorderRadius.circular(14),
                                        border: Border.all(
                                          color: scheme.primary.withValues(alpha: 0.7),
                                          width: 1.4,
                                        ),
                                        color: scheme.primaryContainer.withValues(alpha: 0.22),
                                      )
                                    : null,
                                child: SongTile(
                                  song: song,
                                  selected: isCurrent,
                                  onTap: () => controller.jumpToIndex(index),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (upcomingOffset > 0)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          margin: const EdgeInsets.only(right: 4),
                                          decoration: BoxDecoration(
                                            color: scheme.surfaceContainerHighest,
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '+$upcomingOffset',
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures(),
                                                  ],
                                                ),
                                          ),
                                        ),
                                      IconButton(
                                        tooltip: 'Remove',
                                        icon: const Icon(Icons.close_rounded, size: 18),
                                        onPressed: () => controller.removeFromQueue(index),
                                      ),
                                      const Icon(Icons.drag_handle_rounded),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            controller.clearQueue();
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.delete_sweep_rounded),
                          label: const Text('Clear'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: () {
                            controller.jumpToCurrent();
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.my_location_rounded),
                          label: const Text('Jump to current'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Shows the nested queue sheet over the player.
Future<void> showQueueSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const QueueSheet(),
    );

/// The repeat-mode label used by the queue header.
String repeatLabel(RepeatMode mode) => switch (mode) {
      RepeatMode.off => 'Repeat off',
      RepeatMode.all => 'Repeat all',
      RepeatMode.one => 'Repeat one',
    };

/// The shuffle label used by the queue header.
String shuffleLabel(ShuffleMode mode) => switch (mode) {
      ShuffleMode.off => 'Shuffle off',
      ShuffleMode.songs => 'Shuffle songs',
      ShuffleMode.albums => 'Shuffle albums',
    };

/// A compact queue preview used on the home screen.
class QueuePreview extends ConsumerWidget {
  const QueuePreview({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final queue = ref.watch(playerControllerProvider.select((s) => s.queue));
    final upcoming = queue.upcoming.take(3).toList();
    if (upcoming.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Up next'),
        for (final Song song in upcoming)
          SongTile(song: song, showArtwork: true),
      ],
    );
  }
}
