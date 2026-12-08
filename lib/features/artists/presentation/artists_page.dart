import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/layout/breakpoints.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fast_scroller.dart';
import '../../library/data/library_providers.dart';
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
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Artists',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            Text(
                              '${list.length} artists',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Album artists',
                        onPressed: () => context.push(AlbumArtistsPage.routeName),
                        icon: const Icon(Icons.library_music_outlined),
                      ),
                      PopupMenuButton<CollectionSort>(
                        tooltip: 'Sort',
                        initialValue: ref.watch(artistSortProvider),
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).artists(value),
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
              if (columns == 1)
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 96),
                  sliver: SliverFixedExtentList.builder(
                    itemExtent: 72.0,
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final artist = list[index];
                      return ListTile(
                        leading: ClipOval(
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
                        title: Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text('${artist.songCount} songs'),
                        onTap: () => context.push(
                          '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
                        ),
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

class _ArtistTile extends StatelessWidget {
  const _ArtistTile({required this.artist});

  final Artist artist;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => context.push(
        '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
      ),
      child: Column(
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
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
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh.withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.play_arrow_rounded,
                      size: 20,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              ],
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
