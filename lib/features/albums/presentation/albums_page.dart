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
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Albums',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                            Text(
                              '${list.length} albums',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<CollectionSort>(
                        tooltip: 'Sort',
                        initialValue: ref.watch(albumSortProvider),
                        onSelected: (value) =>
                            ref.read(sortActionsProvider).albums(value),
                        itemBuilder: (_) => [
                          for (final value in CollectionSort.values)
                            PopupMenuItem(value: value, child: Text(value.label)),
                        ],
                        icon: const Icon(Icons.sort_rounded),
                      ),
                      IconButton(
                        tooltip: 'Grid size',
                        onPressed: () => _chooseColumns(context, ref),
                        icon: Icon(
                          columns == 1
                              ? Icons.view_list_rounded
                              : (columns <= 2
                                  ? Icons.view_agenda_rounded
                                  : Icons.grid_view_rounded),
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
                      return ListTile(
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
                        onTap: () => context.push(
                          '/album?name=${Uri.encodeQueryComponent(album.name)}'
                          '&artist=${Uri.encodeQueryComponent(album.artist)}',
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

class _AlbumTile extends StatelessWidget {
  const _AlbumTile({required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => context.push(
        '/album?name=${Uri.encodeQueryComponent(album.name)}'
        '&artist=${Uri.encodeQueryComponent(album.artist)}',
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: AspectRatio(
              aspectRatio: 1,
              child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => AlbumArtwork(
                    path: album.artworkPath,
                    label: album.name,
                    size: constraints.maxWidth,
                    borderRadius: 22,
                  ),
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
