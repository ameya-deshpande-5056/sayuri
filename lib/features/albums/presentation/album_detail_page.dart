import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../shell/presentation/selection.dart';

/// Artist information from metadata providers.
class ArtistInfo {
  const ArtistInfo({this.imageUrl, this.bio});
  final String? imageUrl;
  final String? bio;
}

/// A shared artwork header used by album, artist, genre and playlist detail.
/// A shared artwork header used by album, artist, genre and playlist detail.
class DetailHeader extends StatelessWidget {
  const DetailHeader({
    super.key,
    required this.title,
    required this.subtitle,
    required this.artworkPath,
    required this.trailingText,
    required this.onPlay,
    required this.onShuffle,
    this.circular = false,
    this.artistInfo,
  });

  final String title;
  final String subtitle;
  final String? artworkPath;
  final String trailingText;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final bool circular;
  final ArtistInfo? artistInfo;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final artSize = (width * 0.34).clamp(120.0, 180.0);
    final art = AlbumArtwork(
      path: artworkPath,
      label: title,
      size: artSize,
      borderRadius: circular ? artSize / 2 : 18,
      icon: circular ? Icons.person_rounded : Icons.album_rounded,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              circular
                  ? ClipOval(
                      child: SizedBox(width: artSize, height: artSize, child: art),
                    )
                  : art,
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      trailingText,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (artistInfo case final info?) ...[
            const SizedBox(height: 4),
            Row(
              children: [
                if (info.imageUrl != null)
                  Expanded(
                    child: Image.network(
                      info.imageUrl!,
                      fit: BoxFit.cover,
                      width: artSize,
                      height: artSize,
                      errorBuilder: (context, error, stackTrace) =>
                          const Icon(Icons.error_outline),
                    ),
                  )
                else
                  SizedBox(width: artSize),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        info.bio ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ] else ...[
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              FilledButton.icon(
                onPressed: onPlay,
                icon: const Icon(Icons.play_arrow_rounded),
                label: const Text('Play'),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: onShuffle,
                icon: const Icon(Icons.shuffle_rounded),
                label: const Text('Shuffle'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class AlbumDetailPage extends ConsumerWidget {
  const AlbumDetailPage({super.key, required this.name, required this.artist});

  final String name;
  final String artist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(albumSongsProvider((name, artist)));
    final albums = ref.watch(allAlbumsProvider);
    final album = albums.valueOrNull?.where(
      (a) => a.name == name && a.artist == artist,
    );
    final summary = (album == null || album.isEmpty) ? null : album.first;
    final pinned = ref.watch(pinnedItemsProvider).valueOrNull ?? const [];
    final isPinned =
        pinned.any((p) => p.type == 'album' && p.itemId == name);

    return Scaffold(
      appBar: AppBar(
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Go to artist',
            onPressed: () => openArtist(context, artist),
            icon: const Icon(Icons.person_rounded),
          ),
          IconButton(
            tooltip: isPinned ? 'Unpin' : 'Pin to home',
            onPressed: () {
              final actions = ref.read(libraryActionsProvider);
              if (isPinned) {
                actions.unpin('album', name);
              } else {
                actions.pin('album', name);
              }
            },
            icon: Icon(
              isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
            ),
          ),
        ],
      ),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not open album',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.album_outlined,
              title: 'Album not found',
              message: 'It may have moved since the last scan.',
            );
          }
          final player = ref.read(playerControllerProvider.notifier);
          final total = list.fold(Duration.zero, (t, s) => t + s.duration);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: DetailHeader(
                  title: name,
                  subtitle: artist,
                  artworkPath: summary?.artworkPath ?? list.first.artworkPath,
                  trailingText:
                      '${plural(list.length, 'song')} · ${formatTotalDuration(total)}'
                      '${summary?.year == null ? '' : ' · ${summary!.year}'}',
                  onPlay: () => player.playQueue(
                    list,
                    source: PlaybackSource(name, icon: 'album'),
                  ),
                  onShuffle: () async {
                    await player.playQueue(
                      List<Song>.of(list)..shuffle(),
                      source: PlaybackSource(name, icon: 'album'),
                      shuffle: ShuffleMode.songs,
                    );
                  },
                ),
              ),
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final song = list[index];
                  return SongTile(
                    song: song,
                    index: index,
                    showAlbum: false,
                    onTap: () => player.playSong(song, context: list),
                    trailing: IconButton(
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

/// Routes to the artist page from a song or album header.
void openArtist(BuildContext context, String artist) => context.push(
      '/artist?name=${Uri.encodeQueryComponent(artist)}',
    );
