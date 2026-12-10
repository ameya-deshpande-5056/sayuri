import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/delimiter_picker.dart';
import '../../library/data/artwork_override_store.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../share/data/share_service.dart';
import '../../tags/presentation/tag_editor_page.dart'
    show pickArtworkWithFilePicker;
import 'selection.dart';

/// Shows the Oto-style context menu for an [Album].
Future<void> showAlbumMenuSheet(BuildContext context, Album album) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => AlbumMenuSheet(album: album),
  );
}

/// Shows the Oto-style context menu for an artist.
Future<void> showArtistMenuSheet(
  BuildContext context, {
  required String name,
  required int songCount,
  String? artworkPath,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => ArtistMenuSheet(
      name: name,
      songCount: songCount,
      artworkPath: artworkPath,
    ),
  );
}

/// Shows the Oto-style context menu for a [Genre].
Future<void> showGenreMenuSheet(BuildContext context, Genre genre) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => GenreMenuSheet(genre: genre),
  );
}

class AlbumMenuSheet extends ConsumerWidget {
  const AlbumMenuSheet({super.key, required this.album});

  final Album album;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(albumSongsProvider((album.name, album.artist)));
    final songs = songsAsync.valueOrNull ?? const <Song>[];
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);
    final pinned = ref.watch(pinnedItemsProvider).valueOrNull ?? const [];
    final isPinned =
        pinned.any((p) => p.type == 'album' && p.itemId == album.name);
    final scheme = Theme.of(context).colorScheme;
    void close() => Navigator.pop(context);

    Widget groupCard(List<Widget> tiles) {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(18),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < tiles.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  thickness: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.35),
                ),
              tiles[i],
            ],
          ],
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Row(
                children: [
                  AlbumArtwork(
                    path: album.artworkPath,
                    label: album.name,
                    size: 52,
                    borderRadius: 10,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          album.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '${album.artist} · ${plural(album.songCount, 'song')}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            groupCard([
              ListTile(
                leading: const Icon(Icons.playlist_play_rounded),
                title: const Text('Play next'),
                enabled: songs.isNotEmpty,
                onTap: () {
                  player.addToQueue(songs, next: true);
                  close();
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded),
                title: const Text('Add to queue'),
                enabled: songs.isNotEmpty,
                onTap: () {
                  player.addToQueue(songs);
                  close();
                },
              ),
              ListTile(
                leading: const Icon(Icons.queue_music_rounded),
                title: const Text('Add to playlist'),
                enabled: songs.isNotEmpty,
                onTap: () {
                  close();
                  showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => AddToPlaylistDialog(
                      songIds: [for (final s in songs) s.id],
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                ),
                title: Text(isPinned ? 'Unpin from home' : 'Pin to home'),
                onTap: () {
                  if (isPinned) {
                    actions.unpin('album', album.name);
                  } else {
                    actions.pin('album', album.name);
                  }
                  close();
                },
              ),
            ]),
            groupCard([
              ListTile(
                leading: const Icon(Icons.person_rounded),
                title: const Text('Go to artist'),
                onTap: () {
                  close();
                  openArtistPicker(context, ref, album.artist);
                },
              ),
            ]),
            groupCard([
              ListTile(
                leading: const Icon(Icons.edit_note_rounded),
                title: const Text('Edit album tags'),
                onTap: () {
                  close();
                  context.push(
                    '/tag-editor?album=${Uri.encodeQueryComponent(album.name)}'
                    '&artist=${Uri.encodeQueryComponent(album.artist)}',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('Choose artwork'),
                onTap: () async {
                  close();
                  final picked = await pickArtworkWithFilePicker();
                  if (picked == null) return;
                  final path = await saveArtworkOverrideFile(
                    picked,
                    'album-${album.name.hashCode}-${album.artist.hashCode}',
                  );
                  await actions.setArtworkOverride(
                    'album',
                    '${album.name}\u0000${album.artist}',
                    path,
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.ios_share_rounded),
                title: const Text('Share'),
                enabled: songs.isNotEmpty,
                onTap: () {
                  close();
                  ref
                      .read(shareServiceProvider)
                      .songFiles(songs, subject: album.name);
                },
              ),
              ListTile(
                leading: const Icon(Icons.block_rounded),
                title: const Text('Blacklist album'),
                enabled: songs.isNotEmpty || album.songIds.isNotEmpty,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  close();
                  final paths = await actions.blacklistAlbum(album);
                  if (paths.isEmpty) return;
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text('Blacklisted "${album.name}"'),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () =>
                            actions.setSongsBlacklisted(paths, false),
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(Icons.delete_forever_rounded, color: scheme.error),
                title: Text(
                  'Delete from device',
                  style: TextStyle(color: scheme.error),
                ),
                enabled: songs.isNotEmpty,
                onTap: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final confirmed = await confirm(
                    context,
                    title: 'Delete "${album.name}"?',
                    message:
                        '${plural(songs.length, 'audio file')} will be removed from this device. This cannot be undone.',
                    action: 'Delete',
                  );
                  if (!confirmed) return;
                  if (context.mounted) Navigator.pop(context);
                  final report = await actions.deleteFromDevice(songs);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        report.hasFailures
                            ? 'Deleted ${report.deleted}/${songs.length} (${report.failed.first.error})'
                            : 'Deleted ${album.name}',
                      ),
                    ),
                  );
                },
              ),
            ]),
          ],
        ),
      ),
    );
  }
}

class ArtistMenuSheet extends ConsumerWidget {
  const ArtistMenuSheet({
    super.key,
    required this.name,
    required this.songCount,
    this.artworkPath,
  });

  final String name;
  final int songCount;
  final String? artworkPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(artistSongsProvider(name));
    final songs = songsAsync.valueOrNull ?? const <Song>[];
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    void close() => Navigator.pop(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  ClipOval(
                    child: AlbumArtwork(
                      path: artworkPath,
                      label: name,
                      size: 52,
                      borderRadius: 26,
                      icon: Icons.person_rounded,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          plural(songCount, 'song'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Play'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                player.playQueue(
                  songs,
                  source: PlaybackSource(name, icon: 'artist'),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.shuffle_rounded),
              title: const Text('Shuffle'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                player.playQueue(
                  List<Song>.of(songs)..shuffle(),
                  source: PlaybackSource(name, icon: 'artist'),
                  shuffle: ShuffleMode.songs,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Play next'),
              enabled: songs.isNotEmpty,
              onTap: () {
                player.addToQueue(songs, next: true);
                close();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Add to queue'),
              enabled: songs.isNotEmpty,
              onTap: () {
                player.addToQueue(songs);
                close();
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: const Text('Add to playlist'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => AddToPlaylistDialog(
                    songIds: [for (final s in songs) s.id],
                  ),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.image_outlined),
              title: const Text('Choose artwork'),
              onTap: () async {
                close();
                final picked = await pickArtworkWithFilePicker();
                if (picked == null) return;
                final path = await saveArtworkOverrideFile(
                  picked,
                  'artist-${name.hashCode}',
                );
                await actions.setArtworkOverride('artist', name, path);
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share_rounded),
              title: const Text('Share'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                ref.read(shareServiceProvider).songFiles(songs, subject: name);
              },
            ),
            ListTile(
              leading: Icon(Icons.delete_forever_rounded, color: scheme.error),
              title: Text(
                'Delete from device',
                style: TextStyle(color: scheme.error),
              ),
              enabled: songs.isNotEmpty,
              onTap: () async {
                final messenger = ScaffoldMessenger.of(context);
                final confirmed = await confirm(
                  context,
                  title: 'Delete all songs by "$name"?',
                  message:
                      '${plural(songs.length, 'audio file')} will be removed from this device. This cannot be undone.',
                  action: 'Delete',
                );
                if (!confirmed) return;
                if (context.mounted) Navigator.pop(context);
                final report = await actions.deleteFromDevice(songs);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      report.hasFailures
                          ? 'Deleted ${report.deleted}/${songs.length} (${report.failed.first.error})'
                          : 'Deleted ${report.deleted} songs',
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class GenreMenuSheet extends ConsumerWidget {
  const GenreMenuSheet({super.key, required this.genre});

  final Genre genre;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songsAsync = ref.watch(genreSongsProvider(genre.name));
    final songs = songsAsync.valueOrNull ?? const <Song>[];
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);
    final pinned = ref.watch(pinnedItemsProvider).valueOrNull ?? const [];
    final isPinned =
        pinned.any((p) => p.type == 'genre' && p.itemId == genre.name);
    void close() => Navigator.pop(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const CircleAvatar(child: Icon(Icons.category_rounded)),
              title: Text(genre.name),
              subtitle: Text(plural(genre.songCount, 'song')),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Play'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                player.playQueue(
                  songs,
                  source: PlaybackSource(genre.name, icon: 'genre'),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.shuffle_rounded),
              title: const Text('Shuffle'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                player.playQueue(
                  List<Song>.of(songs)..shuffle(),
                  source: PlaybackSource(genre.name, icon: 'genre'),
                  shuffle: ShuffleMode.songs,
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Play next'),
              enabled: songs.isNotEmpty,
              onTap: () {
                player.addToQueue(songs, next: true);
                close();
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Add to queue'),
              enabled: songs.isNotEmpty,
              onTap: () {
                player.addToQueue(songs);
                close();
              },
            ),
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: const Text('Add to playlist'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => AddToPlaylistDialog(
                    songIds: [for (final s in songs) s.id],
                  ),
                );
              },
            ),
            ListTile(
              leading: Icon(
                isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
              ),
              title: Text(isPinned ? 'Unpin from home' : 'Pin to home'),
              onTap: () {
                if (isPinned) {
                  actions.unpin('genre', genre.name);
                } else {
                  actions.pin('genre', genre.name);
                }
                close();
              },
            ),
            ListTile(
              leading: const Icon(Icons.ios_share_rounded),
              title: const Text('Share'),
              enabled: songs.isNotEmpty,
              onTap: () {
                close();
                ref
                    .read(shareServiceProvider)
                    .songFiles(songs, subject: genre.name);
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Contextual multi-selection AppBar scoped to a specific list of [songs].
class SelectionScopeAppBar extends ConsumerWidget
    implements PreferredSizeWidget {
  const SelectionScopeAppBar({
    super.key,
    required this.songs,
    this.onRemoveSelected,
    this.removeLabel = 'Remove from playlist',
  });

  final List<Song> songs;
  final Future<void> Function(List<Song> selected)? onRemoveSelected;
  final String removeLabel;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = ref.watch(selectionProvider);
    final controller = ref.read(selectionProvider.notifier);
    final selectedSongs = [
      for (final song in songs)
        if (selection.contains(song.id)) song,
    ];

    return AppBar(
      leading: IconButton(
        tooltip: 'Clear selection',
        onPressed: controller.clear,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${selectedSongs.length} selected'),
      actions: [
        IconButton(
          tooltip: 'Select all',
          onPressed: () => controller.selectAll(songs.map((s) => s.id)),
          icon: const Icon(Icons.select_all_rounded),
        ),
        IconButton(
          tooltip: 'Add to playlist',
          onPressed: selectedSongs.isEmpty
              ? null
              : () {
                  final ids = [for (final s in selectedSongs) s.id];
                  controller.clear();
                  showModalBottomSheet<void>(
                    context: context,
                    showDragHandle: true,
                    builder: (_) => AddToPlaylistDialog(songIds: ids),
                  );
                },
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'More actions',
          onSelected: (value) async {
            if (selectedSongs.isEmpty) return;
            final actions = ref.read(libraryActionsProvider);
            final player = ref.read(playerControllerProvider.notifier);
            final messenger = ScaffoldMessenger.of(context);
            switch (value) {
              case 'play_next':
                player.addToQueue(selectedSongs, next: true);
                controller.clear();
              case 'add_queue':
                player.addToQueue(selectedSongs);
                controller.clear();
              case 'edit_tags':
                final ids = [for (final s in selectedSongs) s.id];
                controller.clear();
                context.push(
                  ids.length == 1
                      ? '/tag-editor?song=${ids.first}'
                      : '/tag-editor?songs=${ids.join(',')}',
                );
              case 'favourite':
                final toFav =
                    selectedSongs.where((s) => !s.isFavorite).toList();
                if (toFav.isNotEmpty) {
                  await actions.setFavorites(toFav, true);
                }
                controller.clear();
              case 'share':
                final targets = List<Song>.of(selectedSongs);
                controller.clear();
                await ref.read(shareServiceProvider).songFiles(targets);
              case 'remove':
                final targets = List<Song>.of(selectedSongs);
                controller.clear();
                await onRemoveSelected?.call(targets);
              case 'blacklist':
                final paths = [for (final s in selectedSongs) s.path];
                controller.clear();
                await actions.setSongsBlacklisted(paths, true);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'Blacklisted ${paths.length} song${paths.length == 1 ? '' : 's'}',
                    ),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () =>
                          actions.setSongsBlacklisted(paths, false),
                    ),
                  ),
                );
              case 'delete':
                final targets = List<Song>.of(selectedSongs);
                final confirmed = await confirm(
                  context,
                  title:
                      'Delete ${targets.length} song${targets.length == 1 ? '' : 's'}?',
                  message:
                      'The selected audio files will be removed from this device. This cannot be undone.',
                  action: 'Delete',
                );
                if (!confirmed) return;
                controller.clear();
                final report = await actions.deleteFromDevice(targets);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      report.hasFailures
                          ? 'Deleted ${report.deleted}/${targets.length} (${report.failed.first.error})'
                          : 'Deleted ${report.deleted} song${report.deleted == 1 ? '' : 's'}',
                    ),
                  ),
                );
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'play_next', child: Text('Play next')),
            const PopupMenuItem(value: 'add_queue', child: Text('Add to queue')),
            const PopupMenuItem(value: 'edit_tags', child: Text('Edit tags')),
            const PopupMenuItem(value: 'favourite', child: Text('Favourite')),
            const PopupMenuItem(value: 'share', child: Text('Share')),
            if (onRemoveSelected != null)
              PopupMenuItem(value: 'remove', child: Text(removeLabel)),
            const PopupMenuItem(value: 'blacklist', child: Text('Blacklist')),
            const PopupMenuItem(
              value: 'delete',
              child: Text('Delete from device'),
            ),
          ],
        ),
      ],
    );
  }
}
