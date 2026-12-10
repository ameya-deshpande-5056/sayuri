import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/delimiter_picker.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../library/data/artwork_override_store.dart';
import '../../shell/presentation/collection_menus.dart';
import '../../shell/presentation/selection.dart';
import '../../tags/presentation/tag_editor_page.dart'
    show pickArtworkWithFilePicker;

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
    this.genres = const [],
    this.onPin,
    this.pinned = false,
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
  final List<String> genres;
  final VoidCallback? onPin;
  final bool pinned;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = MediaQuery.sizeOf(context).width;
    final netUrl = providerPortraitUrl(providerImageUrl: networkImageUrl);

    if (!circular) {
      // Oto fragment_album_detail: 56% width 1:1 cover with 16dp radius,
      // 30-34sp w800 title, 56dp Play/Shuffle 16dp-radius buttons.
      final artSize = (width * 0.56).clamp(168.0, 260.0);
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: artSize,
              height: artSize,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: _HeaderArtwork(
                path: artworkPath,
                networkUrl: netUrl,
                label: title,
                size: artSize,
                borderRadius: 16,
                icon: Icons.album_rounded,
              ),
            ),
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.0,
                      height: 1.1,
                    ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$subtitle · $trailingText',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    letterSpacing: -0.25,
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            if (bio != null && bio!.trim().isNotEmpty) ...[
              const SizedBox(height: 12),
              _ArtistBio(text: bio!.trim(), source: bioSource),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: FilledButton.icon(
                      onPressed: onPlay,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.play_arrow_rounded, size: 22),
                      label: const Text('Play'),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: SizedBox(
                    height: 56,
                    child: FilledButton.tonalIcon(
                      onPressed: onShuffle,
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      icon: const Icon(Icons.shuffle_rounded, size: 22),
                      label: const Text('Shuffle'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    // Oto fragment_detail (Artist/Playlist): 1:0.95 hero image with scrim,
    // large w800 title, 32dp 8dp-radius genre chips, 48dp 24dp-radius row.
    final heroHeight = (width * 0.68).clamp(200.0, 320.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Stack(
          alignment: Alignment.bottomLeft,
          children: [
            SizedBox(
              width: double.infinity,
              height: heroHeight,
              child: _HeaderArtwork(
                path: artworkPath,
                networkUrl: netUrl,
                label: title,
                size: heroHeight,
                borderRadius: 0,
                icon: Icons.person_rounded,
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      scheme.surface.withValues(alpha: 0.72),
                      scheme.surface,
                    ],
                    stops: const [0.35, 0.78, 1.0],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          height: 0.98,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '$subtitle · $trailingText',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          letterSpacing: -0.25,
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (genres.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Row(
              children: [
                for (final genre in genres)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        genre,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (bio != null && bio!.trim().isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _ArtistBio(text: bio!.trim(), source: bioSource),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: onPlay,
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded, size: 24),
                    label: const Text('Play'),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 48,
                height: 48,
                child: FilledButton.tonal(
                  onPressed: onShuffle,
                  style: FilledButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(24),
                    ),
                  ),
                  child: const Icon(Icons.shuffle_rounded, size: 24),
                ),
              ),
              if (onPin != null) ...[
                const SizedBox(width: 12),
                SizedBox(
                  width: 48,
                  height: 48,
                  child: OutlinedButton(
                    onPressed: onPin,
                    style: OutlinedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: Icon(
                      pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Side-by-side header + tracklist in landscape (`br.xml` / `bs.xml`),
/// vertical scroll in portrait.
class ResponsiveDetailView extends StatelessWidget {
  const ResponsiveDetailView({
    super.key,
    required this.header,
    required this.slivers,
  });

  final Widget header;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final isLandscape = size.width > size.height && size.width >= 600;
    if (!isLandscape) {
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: header),
          ...slivers,
        ],
      );
    }
    final leftWidth = (size.width * 0.40).clamp(300.0, 440.0);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          width: leftWidth,
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(bottom: 32),
            child: header,
          ),
        ),
        const VerticalDivider(width: 1, thickness: 1),
        Expanded(
          child: CustomScrollView(slivers: slivers),
        ),
      ],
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
                Flexible(
                  child: Text(
                    'Biography from ${widget.source}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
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
                  tooltip: 'Choose album artwork',
                  onPressed: () async {
                    final picked = await pickArtworkWithFilePicker();
                    if (picked == null || !context.mounted) return;
                    final path = await saveArtworkOverrideFile(
                      picked,
                      'album-${name.hashCode}-${artist.hashCode}',
                    );
                    await ref.read(libraryActionsProvider).setArtworkOverride(
                          'album',
                          '$name\u0000$artist',
                          path,
                        );
                  },
                  icon: const Icon(Icons.image_outlined),
                ),
                IconButton(
                  tooltip: 'Go to artist',
                  onPressed: () => openArtistPicker(context, ref, artist),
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
                if (summary != null)
                  IconButton(
                    tooltip: 'Album options',
                    onPressed: () => showAlbumMenuSheet(context, summary),
                    icon: const Icon(Icons.more_vert_rounded),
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
          return ResponsiveDetailView(
            header: DetailHeader(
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
            slivers: [
              SliverList.builder(
                itemCount: list.length,
                itemBuilder: (context, index) {
                  final song = list[index];
                  final selected = selection.contains(song.id);
                  return SongTile(
                    song: song,
                    index: index,
                    showAlbum: false,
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

/// Routes to the artist page from a song or album header.
void openArtist(BuildContext context, String artist) => context.push(
      '/artist?name=${Uri.encodeQueryComponent(artist)}',
    );
