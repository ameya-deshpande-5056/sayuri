import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/breakpoints.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fast_scroller.dart';
import '../../library/data/library_providers.dart';
import '../../shell/presentation/selection.dart';
import 'album_artists_page.dart';

/// A grid of artists with circular artwork.
class ArtistsPage extends ConsumerStatefulWidget {
  const ArtistsPage({super.key});

  @override
  ConsumerState<ArtistsPage> createState() => _ArtistsPageState();
}

class _ArtistsPageState extends ConsumerState<ArtistsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final artists = ref.watch(allArtistsProvider);
    final settings = ref.watch(settingsProvider);
    final artistSelection = ref.watch(artistSelectionProvider);
    final artistSort = ref.watch(artistSortProvider);
    final scheme = Theme.of(context).colorScheme;
    final size = MediaQuery.sizeOf(context);
    final columns = gridColumnsFor(
      baseColumns: settings.gridCount,
      shortestSide: size.shortestSide,
      width: size.width,
    );

    return ScrollAware(
      child: artists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not read artists',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.person_outline_rounded,
              title: 'No artists yet',
              message: 'Artists appear here once your library is tagged.',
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
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      PopupMenuButton<CollectionSort>(
                        tooltip: 'Sort',
                        initialValue: artistSort,
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).artists(value),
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
                                artistSort.label.toUpperCase(),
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
                      IconButton(
                        tooltip: 'Album artists',
                        onPressed: () => context.push(AlbumArtistsPage.routeName),
                        icon: const Icon(Icons.library_music_outlined),
                      ),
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
                              tooltip: 'Grid view',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ref
                                  .read(settingsProvider.notifier)
                                  .update(
                                    (s) => s.copyWith(
                                      gridCount: s.gridCount <= 1 ? 2 : s.gridCount,
                                    ),
                                  ),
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
                      final artist = list[index];
                      final selected = artistSelection.contains(artist.name);
                      final selecting = artistSelection.isNotEmpty;
                      return ListTile(
                        selected: selected,
                        selectedTileColor:
                            scheme.secondaryContainer.withValues(alpha: 0.45),
                        leading: Container(
                          padding: selected ? const EdgeInsets.all(2) : null,
                          decoration: selected
                              ? BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: scheme.primary,
                                    width: 2.5,
                                  ),
                                )
                              : null,
                          child: ClipOval(
                            child: SizedBox(
                              width: 48,
                              height: 48,
                              child: AlbumArtwork(
                                path: artist.artworkPath,
                                label: artist.name,
                                size: 48,
                                icon: Icons.person_rounded,
                                borderRadius: 24,
                              ),
                            ),
                          ),
                        ),
                        title: Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${artist.songCount} songs'),
                        onLongPress: () => ref
                            .read(artistSelectionProvider.notifier)
                            .toggle(artist.name),
                        onTap: () {
                          if (selecting) {
                            ref
                                .read(artistSelectionProvider.notifier)
                                .toggle(artist.name);
                          } else {
                            context.push(
                              '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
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
                      mainAxisSpacing: 14,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.78,
                    ),
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final artist = list[index];
                      return _ArtistTile(artist: artist);
                    },
                  ),
                ),
            ],
          ),
        );
        },
      ),
    );
  }
}

class _ArtistTile extends ConsumerWidget {
  const _ArtistTile({required this.artist});

  final Artist artist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final artistSelection = ref.watch(artistSelectionProvider);
    final selected = artistSelection.contains(artist.name);
    final selecting = artistSelection.isNotEmpty;

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onLongPress: () =>
          ref.read(artistSelectionProvider.notifier).toggle(artist.name),
      onTap: () {
        if (selecting) {
          ref.read(artistSelectionProvider.notifier).toggle(artist.name);
        } else {
          context.push(
            '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
          );
        }
      },
      child: Column(
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: scheme.primary, width: 3)
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final size = constraints.maxWidth;
                    return ClipOval(
                      child: SizedBox(
                        width: size,
                        height: size,
                        child: AlbumArtwork(
                          path: artist.artworkPath,
                          label: artist.name,
                          size: size,
                          icon: Icons.person_rounded,
                          borderRadius: size / 2,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            artist.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 2),
          Text(
            '${artist.songCount} songs',
            maxLines: 1,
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
