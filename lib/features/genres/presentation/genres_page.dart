import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';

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
                            ref.read(genreSortProvider.notifier).state = value,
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
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final genre = list[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          Theme.of(context).colorScheme.tertiaryContainer,
                      child: Icon(
                        Icons.category_rounded,
                        color: Theme.of(context).colorScheme.onTertiaryContainer,
                      ),
                    ),
                    title: Text(genre.name),
                    subtitle: Text(plural(genre.songCount, 'song')),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push(
                      '/genre?name=${Uri.encodeQueryComponent(genre.name)}',
                    ),
                  );
                },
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
    return Scaffold(
      appBar: AppBar(title: Text(name)),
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
              return SongTile(
                song: song,
                onTap: () => player.playSong(song, context: list),
              );
            },
          );
        },
      ),
    );
  }
}
