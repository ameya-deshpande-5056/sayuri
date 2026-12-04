import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../share/data/share_service.dart';

import '../data/playlist_import_export.dart';

/// User playlists plus the built-in smart playlists and Favourites.
class PlaylistsPage extends ConsumerWidget {
  const PlaylistsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(regularPlaylistsProvider);
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);

    Future<void> create() async {
      final controller = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('New playlist'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Name'),
            onSubmitted: (value) => Navigator.pop(context, value.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, controller.text.trim()),
              child: const Text('Create'),
            ),
          ],
        ),
      );
      if (name == null || name.isEmpty) return;
      final id = await actions.createPlaylist(name);
      if (context.mounted) context.push('/playlist?id=$id');
    }

    return ScrollAware(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Playlists',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        const Text('Your collections and smart lists'),
                      ],
                    ),
                  ),
                  PopupMenuButton<PlaylistSort>(
                    tooltip: 'Sort',
                    initialValue: ref.watch(playlistSortProvider),
                    onSelected: (value) =>
                        ref.read(sortActionsProvider).playlists(value),
                    itemBuilder: (_) => [
                      for (final value in PlaylistSort.values)
                        PopupMenuItem(value: value, child: Text(value.label)),
                    ],
                    icon: const Icon(Icons.sort_rounded),
                  ),
                  IconButton(
                    tooltip: 'Import playlist (M3U, M3U8, PLS)',
                    onPressed: () async {
                      final result = await FilePicker.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: const ['m3u', 'm3u8', 'pls'],
                      );
                      final path = result.isEmpty ? null : result.single.path;
                      if (path == null || !context.mounted) return;
                      final separator = path.lastIndexOf(RegExp(r'[/\\]'));
                      final baseDir = separator >= 0 ? path.substring(0, separator + 1) : null;
                      final fileName = separator >= 0 ? path.substring(separator + 1) : path;
                      final name = fileName
                          .replaceAll(RegExp(r'\.(m3u8?|pls)$', caseSensitive: false), '')
                          .trim();
                      final db = ref.read(databaseProvider);
                      final imported = await PlaylistImportExport.importPlaylist(
                        db,
                        path,
                        name.isEmpty ? 'Imported playlist' : name,
                        baseDir: baseDir,
                      );
                      if (!context.mounted) return;
                      ref.invalidate(regularPlaylistsProvider);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Imported ${imported.$2} songs')),
                      );
                    },
                    icon: const Icon(Icons.file_download_outlined),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'New playlist',
                    onPressed: create,
                    icon: const Icon(Icons.add_rounded),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.errorContainer,
                child: Icon(
                  Icons.favorite_rounded,
                  color: Theme.of(context).colorScheme.onErrorContainer,
                ),
              ),
              title: const Text('Favourites'),
              subtitle: const Text('Smart playlist'),
              trailing: IconButton(
                tooltip: 'Shuffle favourites',
                onPressed: () async {
                  final songs = await ref.read(favoritesProvider.future);
                  if (songs.isEmpty) return;
                  await player.playQueue(
                    List<Song>.of(songs)..shuffle(),
                    source: PlaybackSource.favorites,
                    shuffle: ShuffleMode.songs,
                  );
                },
                icon: const Icon(Icons.shuffle_rounded),
              ),
              onTap: () => context.push('/playlist?id=${Playlist.favoritesPlaylistId}'),
            ),
          ),
          const SliverToBoxAdapter(child: Divider()),
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SectionHeader(
                  title: 'Smart playlists',
                  subtitle: 'Generated from your play history',
                ),
                for (final smart in SmartPlaylist.values)
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_rounded),
                    title: Text(smart.label),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => context.push('/playlist?smart=${smart.name}'),
                  ),
                const Divider(),
                const SectionHeader(title: 'Your playlists'),
              ],
            ),
          ),
          playlists.when(
            loading: () => const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Could not read playlists',
                message: '$error',
              ),
            ),
            data: (list) => list.isEmpty
                ? const SliverToBoxAdapter(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.queue_music_outlined,
                      title: 'No playlists yet',
                      message: 'Create one and start adding songs.',
                    ),
                  )
                : SliverList.builder(
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final playlist = list[index];
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor:
                              Theme.of(context).colorScheme.secondaryContainer,
                          child: Icon(
                            Icons.queue_music_rounded,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSecondaryContainer,
                          ),
                        ),
                        title: Text(playlist.name),
                        subtitle: Text(
                          '${playlist.songCount} songs'
                          '${playlist.description == null ? '' : ' · ${playlist.description}'}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (playlist.isFavorite)
                              const Icon(Icons.push_pin_rounded, size: 18),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                        onTap: () => context.push('/playlist?id=${playlist.id}'),
                        onLongPress: () => showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (context) => PlaylistMenu(
                            playlist: playlist,
                            onDeleted: () {
                              Navigator.pop(context);
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }
}

/// Rename, pin and delete actions for a playlist.
class PlaylistMenu extends ConsumerWidget {
  const PlaylistMenu({
    super.key,
    required this.playlist,
    this.onDeleted,
    this.onRename,
  });

  final Playlist playlist;
  final VoidCallback? onDeleted;
  final ValueChanged<String>? onRename;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.edit_rounded),
            title: const Text('Rename playlist'),
            onTap: () async {
              final controller = TextEditingController(text: playlist.name);
              final name = await showDialog<String>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Rename playlist'),
                  content: TextField(
                    controller: controller,
                    autofocus: true,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () =>
                          Navigator.pop(context, controller.text.trim()),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              );
              if (name == null || name.isEmpty) return;
              await actions.renamePlaylist(playlist.id, name);
              onRename?.call(name);
              if (context.mounted) Navigator.pop(context);
            },
          ),
          ListTile(
            leading: Icon(
              playlist.isFavorite
                  ? Icons.push_pin_rounded
                  : Icons.push_pin_outlined,
            ),
            title: Text(playlist.isFavorite ? 'Unpin playlist' : 'Pin playlist'),
            onTap: () async {
              await actions.favoritePlaylist(playlist.id, !playlist.isFavorite);
              if (context.mounted) Navigator.pop(context);
            },
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              'Delete playlist',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            onTap: () async {
              final confirmed = await confirm(
                context,
                title: 'Delete ${playlist.name}?',
                message: 'The playlist is removed. Your songs stay on disk.',
                action: 'Delete',
              );
              if (!confirmed) return;
              await actions.deletePlaylist(playlist.id);
              onDeleted?.call();
            },
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Export playlist as M3U'),
            onTap: () async {
              final db = ref.read(databaseProvider);
              final songs = await db.playlistSongs(playlist.id);
              final text = PlaylistImportExport.buildM3u8(songs);
              final safeName =
                  playlist.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
              await FilePicker.saveFile(
                dialogTitle: 'Export playlist',
                fileName: '$safeName.m3u8',
                bytes: utf8.encode(text),
                mimeType: 'audio/x-mpegurl',
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Export playlist as PLS'),
            onTap: () async {
              final db = ref.read(databaseProvider);
              final songs = await db.playlistSongs(playlist.id);
              final text = PlaylistImportExport.buildPls(songs);
              final safeName =
                  playlist.name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
              await FilePicker.saveFile(
                dialogTitle: 'Export playlist',
                fileName: '$safeName.pls',
                bytes: utf8.encode(text),
                mimeType: 'audio/x-scpls',
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('Share playlist'),
            subtitle: const Text('Send it as an M3U file'),
            onTap: () async {
              final db = ref.read(databaseProvider);
              final songs = await db.playlistSongs(playlist.id);
              if (context.mounted) Navigator.pop(context);
              await ref.read(shareServiceProvider).playlistFile(
                    name: playlist.name,
                    contents: PlaylistImportExport.buildM3u8(songs),
                  );
            },
          ),
        ],
      ),
    );
  }
}
