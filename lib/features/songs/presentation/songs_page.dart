import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fast_scroller.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../shell/presentation/selection.dart';

/// The full song list with sorting, selection and shuffle-all.
class SongsPage extends ConsumerStatefulWidget {
  const SongsPage({super.key});

  @override
  ConsumerState<SongsPage> createState() => _SongsPageState();
}

class _SongsPageState extends ConsumerState<SongsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final songs = ref.watch(allSongsProvider);
    final sort = ref.watch(songsSortProvider);
    final selection = ref.watch(selectionProvider);
    final selectionMode = selection.isNotEmpty;
    final player = ref.read(playerControllerProvider.notifier);
    final playingSongId =
        ref.watch(playerControllerProvider.select((s) => s.current?.id));

    return ScrollAware(
      child: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not read your library',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.music_note_outlined,
              title: 'No songs yet',
              message: 'Scan your music folder to fill this list.',
              action: FilledButton.icon(
                onPressed: () =>
                    ref.read(scanControllerProvider.notifier).scanAll(),
                icon: const Icon(Icons.search_rounded),
                label: const Text('Scan library'),
              ),
            );
          }
          return OtoFastScroller(
            controller: _scrollController,
            labels: list.map((s) => s.title).toList(),
            child: CustomScrollView(
              controller: _scrollController,
              cacheExtent: 250,
              slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Songs',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            Text(
                              '${list.length} tracks · ${formatTotalDuration(
                                list.fold<Duration>(
                                  Duration.zero,
                                  (total, song) => total + song.duration,
                                ),
                              )}',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<SongsSort>(
                        tooltip: 'Sort',
                        initialValue: sort,
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).songs(value),
                        itemBuilder: (context) => [
                          for (final value in SongsSort.values)
                            PopupMenuItem(value: value, child: Text(value.label)),
                        ],
                      ),
                      IconButton(
                        tooltip: 'Shuffle all',
                        onPressed: () async {
                          final shuffled = List<Song>.of(list)..shuffle();
                          await player.playQueue(
                            shuffled,
                            source: PlaybackSource.shuffle,
                            shuffle: ShuffleMode.songs,
                          );
                        },
                        icon: const Icon(Icons.shuffle_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              // Fixed item extent makes OtoFastScroller jumpTo O(1) across
              // thousands of songs instead of estimating variable heights.
              SliverFixedExtentList.builder(
                itemExtent: 72.0,
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final song = list[index];
                  return SongTile(
                    song: song,
                    index: index,
                    selectionMode: selectionMode,
                    selected: selection.contains(song.id),
                    playing: song.id == playingSongId,
                    onTap: () {
                      if (selectionMode) {
                        ref.read(selectionProvider.notifier).toggle(song.id);
                      } else {
                        player.playSong(song, context: list);
                      }
                    },
                    onLongPress: () =>
                        ref.read(selectionProvider.notifier).toggle(song.id),
                    trailing: IconButton(
                      tooltip: 'Song options',
                      icon: const Icon(Icons.more_vert_rounded),
                      onPressed: () => showModalBottomSheet<void>(
                        context: context,
                        showDragHandle: true,
                        builder: (_) => SongMenuSheet(song: song),
                      ),
                    ),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          ),
        );
        },
      ),
    );
  }
}
