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

/// The shared artwork header used by album, artist, genre and playlist detail.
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
    this.networkImageUrl,
    this.bio,
    this.bioSource,
  });

  final String title;
  final String subtitle;
  final String? artworkPath;
  final String trailingText;
  final VoidCallback onPlay;
  final VoidCallback onShuffle;
  final bool circular;
  /// A provider portrait (G10), used only when the files carry no artwork.
  final String? networkImageUrl;
  final String? bio;
  final String? bioSource;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final artSize = (width * 0.34).clamp(120.0, 180.0);
    final art = _HeaderArtwork(
      path: artworkPath,
      networkUrl: providerPortraitUrl(providerImageUrl: networkImageUrl),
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
          if (bio != null && bio!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            _ArtistBio(text: bio!.trim(), source: bioSource),
          ],
          const SizedBox(height: 14),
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

/// The provider portrait URL for a header, or null when it is unusable.
///
/// An artist page shows the artist, not the first song's album cover, so the
/// portrait wins; the files' artwork is the fallback the header draws when the
/// image cannot be loaded (G10).
String? providerPortraitUrl({required String? providerImageUrl}) {
  final url = providerImageUrl?.trim();
  if (url == null || url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  return uri != null && uri.hasScheme && uri.host.isNotEmpty ? url : null;
}

class _HeaderArtwork extends StatelessWidget {
  const _HeaderArtwork({
    required this.path,
    required this.networkUrl,
    required this.label,
    required this.size,
    required this.borderRadius,
    required this.icon,
  });

  final String? path;
  final String? networkUrl;
  final String? label;
  final double size;
  final double borderRadius;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final placeholder = AlbumArtwork(
      path: path,
      label: label,
      size: size,
      borderRadius: borderRadius,
      icon: icon,
    );
    if (networkUrl == null) return placeholder;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          networkUrl!,
          fit: BoxFit.cover,
          // The files' artwork holds the frame while the portrait downloads,
          // and stays if the URL is blocked or dead, so the header is never an
          // empty circle.
          frameBuilder: (context, child, frame, wasSynchronouslyLoaded) =>
              wasSynchronouslyLoaded || frame != null ? child : placeholder,
          errorBuilder: (_, __, ___) => placeholder,
        ),
      ),
    );
  }
}

/// A short provider biography with an expand toggle for the long ones.
class _ArtistBio extends StatefulWidget {
  const _ArtistBio({required this.text, this.source});

  final String text;
  final String? source;

  @override
  State<_ArtistBio> createState() => _ArtistBioState();
}

class _ArtistBioState extends State<_ArtistBio> {
  bool _expanded = false;

  /// Only prose that would actually be cut gets the toggle.
  bool get _collapsible => widget.text.length > 220;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          widget.text,
          maxLines: _expanded ? null : 3,
          overflow: _expanded ? TextOverflow.clip : TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.45,
              ),
        ),
        if (_collapsible || widget.source != null)
          Row(
            children: [
              if (_collapsible)
                TextButton(
                  onPressed: () => setState(() => _expanded = !_expanded),
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(_expanded ? 'Show less' : 'Read more'),
                ),
              if (widget.source != null) ...[
                if (_collapsible) const SizedBox(width: 12),
                Text(
                  'Biography from ${widget.source}',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
            ],
          ),
      ],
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
