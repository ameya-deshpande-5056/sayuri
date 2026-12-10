import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../albums/presentation/album_detail_page.dart';
import '../../library/data/artwork_override_store.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../shell/presentation/collection_menus.dart';
import '../../shell/presentation/selection.dart';
import '../../tags/data/metadata_providers.dart';
import '../../tags/presentation/tag_editor_page.dart'
    show pickArtworkWithFilePicker;

/// All songs by an artist, with their albums and a shared header.
class ArtistDetailPage extends ConsumerWidget {
  const ArtistDetailPage({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(artistSongsProvider(name));
    final albums = ref.watch(allAlbumsProvider);
    // Portrait and biography from Last.fm, iTunes or Wikipedia (G10). The
    // header renders with the local artwork until this resolves, so the screen
    // never waits on the network.
    final info = ref.watch(artistInfoProvider(name)).valueOrNull;
    final selection = ref.watch(selectionProvider);
    final selectionController = ref.read(selectionProvider.notifier);
    final songList = songs.valueOrNull ?? const <Song>[];
    final selecting = selection.isNotEmpty &&
        songList.any((s) => selection.contains(s.id));

    return Scaffold(
      appBar: selecting
          ? SelectionScopeAppBar(songs: songList)
          : AppBar(
              title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
              actions: [
                IconButton(
                  tooltip: 'Choose artist artwork',
                  onPressed: () async {
                    final picked = await pickArtworkWithFilePicker();
                    if (picked == null || !context.mounted) return;
                    final path = await saveArtworkOverrideFile(
                      picked,
                      'artist-${name.hashCode}',
                    );
                    await ref
                        .read(libraryActionsProvider)
                        .setArtworkOverride('artist', name, path);
                  },
                  icon: const Icon(Icons.image_outlined),
                ),
                IconButton(
                  tooltip: 'Artist options',
                  onPressed: () => showArtistMenuSheet(
                    context,
                    name: name,
                    songCount: songList.length,
                    artworkPath:
                        songList.isEmpty ? null : songList.first.artworkPath,
                  ),
                  icon: const Icon(Icons.more_vert_rounded),
                ),
              ],
            ),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not open artist',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.person_outline_rounded,
              title: 'Artist not found',
              message: 'Their tracks may have been renamed or moved.',
            );
          }
          final player = ref.read(playerControllerProvider.notifier);
          final artistAlbums = (albums.valueOrNull ?? const <Album>[])
              .where((album) => album.artist == name)
              .toList();
          final total = list.fold(Duration.zero, (t, s) => t + s.duration);
          return ResponsiveDetailView(
            header: DetailHeader(
              title: name,
              subtitle:
                  '${artistAlbums.length} albums · ${plural(list.length, 'song')}',
              artworkPath: list.first.artworkPath,
              networkImageUrl: info?.imageUrl,
              bio: info?.bio,
              bioSource: info?.bioSource,
              trailingText: formatTotalDuration(total),
              circular: true,
              onPlay: () => player.playQueue(
                list,
                source: PlaybackSource(name, icon: 'artist'),
              ),
              onShuffle: () async {
                await player.playQueue(
                  List<Song>.of(list)..shuffle(),
                  source: PlaybackSource(name, icon: 'artist'),
                  shuffle: ShuffleMode.songs,
                );
              },
            ),
            slivers: [
              if (artistAlbums.isNotEmpty)
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SectionHeader(title: 'Albums'),
                      SizedBox(
                        height: 158,
                        child: ListView.builder(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: artistAlbums.length,
                          itemBuilder: (context, index) {
                            final album = artistAlbums[index];
                            return _AlbumCard(album: album);
                          },
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              const SliverToBoxAdapter(
                child: SectionHeader(title: 'Songs'),
              ),
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final song = list[index];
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
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }
}

class _AlbumCard extends StatelessWidget {
  const _AlbumCard({required this.album});

  final Album album;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 112,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push(
            '/album?name=${Uri.encodeQueryComponent(album.name)}'
            '&artist=${Uri.encodeQueryComponent(album.artist)}',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AlbumArtwork(
                path: album.artworkPath,
                label: album.name,
                size: 112,
                borderRadius: 14,
              ),
              const SizedBox(height: 6),
              Text(
                album.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              Text(
                album.year != null
                    ? '${album.year}'
                    : plural(album.songCount, 'song'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}