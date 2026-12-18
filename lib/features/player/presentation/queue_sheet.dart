import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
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
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Close',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Text(
                            'Up next',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w500),
                          ),
                          Text(
                            '${songs.length} tracks · ${formatTotalDuration(
                              songs.fold<Duration>(
                                Duration.zero,
                                (total, song) => total + song.duration,
                              ),
                            )}',
                            style: Theme.of(context)
                                .textTheme
                                .bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    if (songs.isNotEmpty)
                      IconButton(
                        tooltip: 'Save queue as playlist',
                        onPressed: () async {
                          final controller = TextEditingController(
                            text: 'Queue ${DateTime.now().month}/'
                                '${DateTime.now().day}',
                          );
                          final name = await showDialog<String>(
                            context: context,
                            builder: (context) => AlertDialog(
                              title: const Text('Save queue as playlist'),
                              content: TextField(
                                controller: controller,
                                autofocus: true,
                                decoration: const InputDecoration(
                                  labelText: 'Playlist name',
                                ),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(context),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(
                                    context,
                                    controller.text.trim(),
                                  ),
                                  child: const Text('Save'),
                                ),
                              ],
                            ),
                          );
                          if (name == null || name.isEmpty) return;
                          final actions = ref.read(libraryActionsProvider);
                          final id = await actions.createPlaylist(name);
                          await actions.addToPlaylist(
                            id,
                            songs.map((song) => song.id).toList(),
                          );
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                        },
                        icon: const Icon(Icons.playlist_add_check_rounded),
                      ),
                    if (songs.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear queue',
                        onPressed: () {
                          controller.clearQueue();
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.clear_all_rounded),
                      )
                    else
                      const SizedBox(width: 48),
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
                            child: Container(
                                margin: EdgeInsets.only(
                                  left: 12,
                                  right: 12,
                                  bottom: isCurrent ? 10 : 2,
                                  top: isCurrent ? 2 : 0,
                                ),
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? scheme.surfaceContainerHigh
                                          .withValues(alpha: 0.6)
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(14),
                                  border: isCurrent
                                      ? Border.all(
                                          color: scheme.primary
                                              .withValues(alpha: 0.65),
                                          width: 1.2,
                                        )
                                      : null,
                                ),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 2,
                                  ),
                                  leading: SizedBox(
                                    width: 48,
                                    height: 48,
                                    child: Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: AlbumArtwork(
                                            path: song.artworkPath,
                                            label: song.displayAlbum,
                                            size: 46,
                                          ),
                                        ),
                                        if (!isCurrent && upcomingOffset > 0)
                                          Positioned(
                                            right: 0,
                                            bottom: 0,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 5,
                                                vertical: 1,
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    scheme.surfaceContainerHigh,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                border: Border.all(
                                                  color: scheme.outlineVariant,
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Text(
                                                '$upcomingOffset',
                                                style: Theme.of(context)
                                                    .textTheme
                                                    .labelSmall
                                                    ?.copyWith(
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontFeatures: const [
                                                        FontFeature
                                                            .tabularFigures(),
                                                      ],
                                                    ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  title: Text(
                                    song.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: isCurrent
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: isCurrent
                                          ? scheme.primary
                                          : scheme.onSurface,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${song.displayArtist} • ${formatDuration(song.duration)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                  trailing: ReorderableDragStartListener(
                                    index: index,
                                    child: const Padding(
                                      padding: EdgeInsets.all(8),
                                      child: Icon(Icons.drag_handle_rounded),
                                    ),
                                  ),
                                  onTap: () => controller.jumpToIndex(index),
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
                            if (scrollController.hasClients && currentIndex >= 0) {
                              final target = (currentIndex * 72.0).clamp(
                                0.0,
                                scrollController.position.maxScrollExtent,
                              );
                              scrollController.animateTo(
                                target,
                                duration: const Duration(milliseconds: 320),
                                curve: Curves.easeOutCubic,
                              );
                            } else {
                              controller.jumpToCurrent();
                              Navigator.pop(context);
                            }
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
      sheetAnimationStyle: const AnimationStyle(
        duration: Duration(milliseconds: 340),
        reverseDuration: Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      ),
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
