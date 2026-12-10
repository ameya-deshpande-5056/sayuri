import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/breakpoints.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fast_scroller.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../shell/presentation/collection_menus.dart';
import '../../shell/presentation/selection.dart';

/// The album grid with an adjustable column count.
class AlbumsPage extends ConsumerStatefulWidget {
  const AlbumsPage({super.key});

  @override
  ConsumerState<AlbumsPage> createState() => _AlbumsPageState();
}

class _AlbumsPageState extends ConsumerState<AlbumsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final albums = ref.watch(allAlbumsProvider);
    final settings = ref.watch(settingsProvider);
    final albumSelection = ref.watch(albumSelectionProvider);
    final albumSort = ref.watch(albumSortProvider);
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final columns = gridColumnsFor(
      baseColumns: settings.gridCount,
      shortestSide: size.shortestSide,
      width: size.width,
    );

    return ScrollAware(
      child: albums.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not read albums',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.album_outlined,
              title: 'No albums yet',
              message: 'Scan a folder with tagged music to see albums here.',
            );
          }
          return OtoFastScroller(
            controller: _scrollController,
            labels: list.map((a) => a.name).toList(),
            child: CustomScrollView(
              controller: _scrollController,
              cacheExtent: 250,
              slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                  child: Row(
                    children: [
                      PopupMenuButton<CollectionSort>(
                        tooltip: 'Sort',
                        initialValue: albumSort,
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).albums(value),
                        itemBuilder: (_) => [
                          for (final value in CollectionSort.values)
                            PopupMenuItem(value: value, child: Text(value.label)),
                        ],
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                albumSort.label.toUpperCase(),
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.arrow_upward_rounded, size: 15),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      IconButton.filledTonal(
                        tooltip: 'Shuffle albums',
                        onPressed: () async {
                          final songs = await ref.read(allSongsProvider.future);
                          if (songs.isEmpty) return;
                          await ref.read(playerControllerProvider.notifier).playQueue(
                                List<Song>.of(songs)..shuffle(),
                                source: PlaybackSource.shuffle,
                                shuffle: ShuffleMode.albums,
                              );
                        },
                        style: IconButton.styleFrom(
                          backgroundColor: scheme.surfaceContainerHigh,
                          foregroundColor: scheme.onSurface,
                        ),
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: 'List view',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ref
                                  .read(settingsProvider.notifier)
                                  .update((s) => s.copyWith(gridCount: 1)),
                              icon: Icon(
                                Icons.view_list_rounded,
                                size: 20,
                                color: columns == 1
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                            IconButton(
                              tooltip: 'Grid size',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _chooseColumns(context, ref),
                              icon: Icon(
                                Icons.grid_view_rounded,
                                size: 20,
                                color: columns > 1
                                    ? scheme.primary
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (columns == 1)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 96),
                  sliver: SliverFixedExtentList.builder(
                    itemExtent: 72.0,
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final album = list[index];
                      final key = albumSelectionKey(album);
                      final selected = albumSelection.contains(key);
                      final selecting = albumSelection.isNotEmpty;
                      return ListTile(
                        selected: selected,
                        selectedTileColor:
                            scheme.secondaryContainer.withValues(alpha: 0.45),
                        leading: AlbumArtwork(
                          path: album.artworkPath,
                          label: album.name,
                          size: 52,
                          borderRadius: 10,
                        ),
                        title: Text(
                          album.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          '${album.artist} · ${plural(album.songCount, 'song')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.more_vert_rounded),
                          onPressed: () => showAlbumMenuSheet(context, album),
                        ),
                        onLongPress: () =>
                            ref.read(albumSelectionProvider.notifier).toggle(key),
                        onTap: () {
                          if (selecting) {
                            ref.read(albumSelectionProvider.notifier).toggle(key);
                          } else {
                            context.push(
                              '/album?name=${Uri.encodeQueryComponent(album.name)}'
                              '&artist=${Uri.encodeQueryComponent(album.artist)}',
                            );
                          }
                        },
                      );
                    },
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                  sliver: SliverGrid.builder(
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.74,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, index) =>
                        _AlbumTile(album: list[index]),
                  ),
                ),
            ],
          ),
        );
        },
      ),
    );
  }

  Future<void> _chooseColumns(BuildContext context, WidgetRef ref) async {
    final settings = ref.read(settingsProvider);
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SectionHeader(title: 'Grid size', subtitle: 'Albums per row'),
              RadioGroup<int>(
                groupValue: settings.gridCount.clamp(1, 5),
                onChanged: (value) {
                  if (value != null) Navigator.pop(context, value);
                },
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final count in [1, 2, 3, 4, 5])
                      RadioListTile<int>(
                        value: count,
                        title: Text(count == 1 ? 'List view' : '$count per row'),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (selected != null) {
      ref
          .read(settingsProvider.notifier)
          .update((current) => current.copyWith(gridCount: selected));
    }
  }
}

class _AlbumTile extends ConsumerWidget {
  const _AlbumTile({required this.album});

  final Album album;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final albumSelection = ref.watch(albumSelectionProvider);
    final key = albumSelectionKey(album);
    final selected = albumSelection.contains(key);
    final selecting = albumSelection.isNotEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onLongPress: () => ref.read(albumSelectionProvider.notifier).toggle(key),
      onTap: () {
        if (selecting) {
          ref.read(albumSelectionProvider.notifier).toggle(key);
        } else {
          context.push(
            '/album?name=${Uri.encodeQueryComponent(album.name)}'
            '&artist=${Uri.encodeQueryComponent(album.artist)}',
          );
        }
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: selected
                      ? Border.all(color: scheme.primary, width: 3)
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LayoutBuilder(
                      builder: (context, constraints) => AlbumArtwork(
                        path: album.artworkPath,
                        label: album.name,
                        size: constraints.maxWidth,
                        borderRadius: 20,
                      ),
                    ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.28),
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          tooltip: 'Album options',
                          constraints: const BoxConstraints.tightFor(
                            width: 32,
                            height: 32,
                          ),
                          padding: EdgeInsets.zero,
                          iconSize: 18,
                          color: Colors.white,
                          onPressed: () => showAlbumMenuSheet(context, album),
                          icon: const Icon(Icons.more_vert_rounded),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Material(
                        color: scheme.surfaceContainerHigh
                            .withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () async {
                            if (album.songIds.isEmpty) return;
                            final songs = await ref
                                .read(databaseProvider)
                                .songsByIds(album.songIds);
                            if (songs.isNotEmpty) {
                              await ref
                                  .read(playerControllerProvider.notifier)
                                  .playQueue(
                                    songs,
                                    source:
                                        PlaybackSource(album.name, icon: 'album'),
                                  );
                            }
                          },
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: Icon(
                              Icons.play_arrow_rounded,
                              size: 20,
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            album.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            album.artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
