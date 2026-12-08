import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';

/// Album artists: grouped on the album-artist tag rather than on every artist
/// credited on a track, which is how a compilation's tracks stay under one
/// artist (G36).
class AlbumArtistsPage extends ConsumerWidget {
  const AlbumArtistsPage({super.key});

  static const routeName = '/album-artists';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final artists = ref.watch(albumArtistsProvider);
    final includeSingles = ref.watch(
      settingsProvider.select((s) => s.includeSingles),
    );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Album artists'),
        actions: [
          IconButton(
            tooltip: includeSingles ? 'Hide singles' : 'Include singles',
            onPressed: () => ref.read(settingsProvider.notifier).update(
                  (s) => s.copyWith(includeSingles: !s.includeSingles),
                ),
            icon: Icon(
              includeSingles
                  ? Icons.album_rounded
                  : Icons.library_music_outlined,
            ),
          ),
        ],
      ),
      body: artists.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not read album artists',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.person_outline_rounded,
              title: 'No album artists yet',
              message: 'They appear once your albums carry an album-artist tag.',
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.only(bottom: 96),
            itemCount: list.length,
            itemBuilder: (context, index) {
              final artist = list[index];
              return _AlbumArtistTile(artist: artist);
            },
          );
        },
      ),
    );
  }
}

class _AlbumArtistTile extends StatelessWidget {
  const _AlbumArtistTile({required this.artist});

  final AlbumArtist artist;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: ClipOval(
        child: AlbumArtwork(
          path: artist.artworkPath,
          label: artist.name,
          size: 48,
          icon: Icons.album_rounded,
          borderRadius: 24,
        ),
      ),
      title: Text(artist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        '${artist.albumCount} album${artist.albumCount == 1 ? '' : 's'} · '
        '${artist.songCount} song${artist.songCount == 1 ? '' : 's'}',
      ),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.push(
        '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
      ),
    );
  }
}
