import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../shell/presentation/collection_menus.dart';
import '../../shell/presentation/selection.dart';

/// A simple list of genres, each with its song count.
class GenresPage extends ConsumerWidget {
  const GenresPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final genres = ref.watch(allGenresProvider);

    return ScrollAware(
      child: genres.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not read genres',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.category_outlined,
              title: 'No genres yet',
              message: 'Add genre tags to your files or split combined tags '
                  'in Settings → Library.',
            );
          }
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Genres',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            Text(
                              '${list.length} genres',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<CollectionSort>(
                        tooltip: 'Sort',
                        initialValue: ref.watch(genreSortProvider),
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).genres(value),
                        itemBuilder: (_) => [
                          for (final value in CollectionSort.values)
                            PopupMenuItem(value: value, child: Text(value.label)),
                        ],
                        icon: const Icon(Icons.sort_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                sliver: SliverGrid.builder(
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 1.55,
                  ),
                  itemCount: list.length,
                  itemBuilder: (context, index) {
                    final genre = list[index];
                    final hue = (genre.name.hashCode.abs() % 360).toDouble();
                    final cardColor =
                        HSLColor.fromAHSL(1.0, hue, 0.42, 0.24).toColor();
                    final accentColor =
                        HSLColor.fromAHSL(1.0, hue, 0.65, 0.72).toColor();
                    return Material(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onLongPress: () => showGenreMenuSheet(context, genre),
                        onTap: () => context.push(
                          '/genre?name=${Uri.encodeQueryComponent(genre.name)}',
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(
                                Icons.category_rounded,
                                color: accentColor,
                                size: 24,
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    genre.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium
                                        ?.copyWith(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                  Text(
                                    plural(genre.songCount, 'song'),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                          color: Colors.white
                                              .withValues(alpha: 0.78),
                                        ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 96)),
            ],
          );
        },
      ),
    );
  }
}

/// Songs that carry a specific genre tag.
class GenreDetailPage extends ConsumerWidget {
  const GenreDetailPage({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(genreSongsProvider(name));
    final selection = ref.watch(selectionProvider);
    final selectionController = ref.read(selectionProvider.notifier);
    final songList = songs.valueOrNull ?? const <Song>[];
    final selecting = selection.isNotEmpty &&
        songList.any((s) => selection.contains(s.id));

    return Scaffold(
      appBar: selecting
          ? SelectionScopeAppBar(songs: songList)
          : AppBar(
              title: Text(name),
              actions: [
                IconButton(
                  tooltip: 'Genre options',
                  onPressed: () => showGenreMenuSheet(
                    context,
                    Genre(name: name, songCount: songList.length),
                  ),
                  icon: const Icon(Icons.more_vert_rounded),
                ),
              ],
            ),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not open genre',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.category_outlined,
              title: 'No $name tracks',
              message: 'This genre tag is no longer in your library.',
            );
          }
          final player = ref.read(playerControllerProvider.notifier);
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: list.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          plural(list.length, 'song'),
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => player.playQueue(
                          List<Song>.of(list)..shuffle(),
                          source: PlaybackSource(name, icon: 'genre'),
                        ),
                        icon: const Icon(Icons.shuffle_rounded),
                        label: const Text('Shuffle'),
                      ),
                    ],
                  ),
                );
              }
              final song = list[index - 1];
              final selected = selection.contains(song.id);
              return SongTile(
                song: song,
                selectionMode: selecting,
                selected: selected,
                onLongPress: () => selectionController.toggle(song.id),
                onTap: () {
                  if (selecting) {
                    selectionController.toggle(song.id);
                  } else {
                    player.playSong(song, context: list);
                  }
                },
                trailing: selecting
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.more_vert_rounded),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (_) => SongMenuSheet(song: song),
                        ),
                      ),
              );
            },
          );
        },
      ),
    );
  }
}
