import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/widgets/common.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import 'home_page.dart';

/// Full-screen list (for tracks) or grid (for albums & artists) opened when
/// tapping a Home section's `→` header button.
class HomeSectionPage extends ConsumerWidget {
  const HomeSectionPage({super.key, required this.kind});

  final HomeRowKind kind;

  bool get _isAlbumGrid => switch (kind) {
        HomeRowKind.recentAlbums ||
        HomeRowKind.onRepeatAlbums ||
        HomeRowKind.topAlbums ||
        HomeRowKind.trendingAlbums ||
        HomeRowKind.forgottenAlbums =>
          true,
        _ => false,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowsAsync = ref.watch(homeRowsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        title: Text(kind.label),
      ),
      body: rowsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not load section',
          message: '$err',
        ),
        data: (rows) {
          final row = rows.where((r) => r.kind == kind).firstOrNull;
          if (row == null || row.isEmpty) {
            return const EmptyState(
              icon: Icons.music_note_rounded,
              title: 'Nothing here yet',
              message: 'Play or add music to populate this section.',
            );
          }

          if (row.artists.isNotEmpty) {
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 0.78,
              ),
              itemCount: row.artists.length,
              itemBuilder: (context, index) {
                final artist = row.artists[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.push(
                    '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
                  ),
                  child: Column(
                    children: [
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: AlbumArtwork(
                            path: artist.artworkPath,
                            label: artist.name,
                            size: 160,
                            borderRadius: 80,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        artist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        artist.subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                );
              },
            );
          }

          if (_isAlbumGrid) {
            final albums = _uniqueAlbums(row.songs);
            return GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 16,
                crossAxisSpacing: 14,
                childAspectRatio: 0.76,
              ),
              itemCount: albums.length,
              itemBuilder: (context, index) {
                final song = albums[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => context.push(
                    '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                    '&artist=${Uri.encodeQueryComponent(song.displayArtist)}',
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: AspectRatio(
                          aspectRatio: 1,
                          child: AlbumArtwork(
                            path: song.artworkPath,
                            label: song.displayAlbum,
                            size: 180,
                            borderRadius: 18,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        song.displayAlbum,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        song.displayArtist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                );
              },
            );
          }

          // Track list view
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 32),
            itemCount: row.songs.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => ref
                              .read(playerControllerProvider.notifier)
                              .playQueue(
                                row.songs,
                                source: PlaybackSource(kind.label),
                              ),
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play all'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => ref
                              .read(playerControllerProvider.notifier)
                              .playQueue(
                                List<Song>.of(row.songs)..shuffle(),
                                source: PlaybackSource(kind.label),
                                shuffle: ShuffleMode.songs,
                              ),
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle'),
                        ),
                      ),
                    ],
                  ),
                );
              }
              final song = row.songs[index - 1];
              return ListTile(
                leading: AlbumArtwork(
                  path: song.artworkPath,
                  label: song.displayAlbum,
                  size: 48,
                  borderRadius: 10,
                ),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  '${song.displayArtist} · ${song.displayAlbum}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: () => ref
                    .read(playerControllerProvider.notifier)
                    .playSong(song, context: row.songs),
              );
            },
          );
        },
      ),
    );
  }

  static List<Song> _uniqueAlbums(List<Song> songs) {
    final seen = <String>{};
    final out = <Song>[];
    for (final song in songs) {
      final key =
          '${song.displayAlbum.toLowerCase()}\u0000${song.displayArtist.toLowerCase()}';
      if (seen.add(key)) out.add(song);
    }
    return out;
  }
}
