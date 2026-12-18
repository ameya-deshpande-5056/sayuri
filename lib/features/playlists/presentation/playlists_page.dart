import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fast_scroller.dart';
import '../../library/data/artwork_override_store.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../share/data/share_service.dart';
import '../../tags/presentation/tag_editor_page.dart'
    show pickArtworkWithFilePicker;

import '../../player/data/playback_channel.dart';
import '../data/mediastore_playlist_import.dart';
import '../data/playlist_import_export.dart';

/// User playlists plus the built-in smart playlists and Favourites.
class PlaylistsPage extends ConsumerStatefulWidget {
  const PlaylistsPage({super.key});

  @override
  ConsumerState<PlaylistsPage> createState() => _PlaylistsPageState();
}

class _PlaylistsPageState extends ConsumerState<PlaylistsPage> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(regularPlaylistsProvider);
    final actions = ref.read(libraryActionsProvider);
    final scheme = Theme.of(context).colorScheme;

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

    final smartGridItems = <(String, IconData, Color, String)>[
      (
        'Favorites',
        Icons.favorite_rounded,
        const Color(0xFFEFA59A),
        '/playlist?id=${Playlist.favoritesPlaylistId}',
      ),
      (
        'Recently added',
        Icons.fiber_new_rounded,
        const Color(0xFF90CAF9),
        '/playlist?smart=${SmartPlaylist.recentlyAdded.name}',
      ),
      (
        'Most played',
        Icons.trending_up_rounded,
        const Color(0xFFB5D146),
        '/playlist?smart=${SmartPlaylist.mostPlayed.name}',
      ),
      (
        'History',
        Icons.history_rounded,
        const Color(0xFFB9A7F8),
        '/playlist?smart=${SmartPlaylist.recentlyPlayed.name}',
      ),
    ];

    return ScrollAware(
      child: OtoFastScroller(
        controller: _scrollController,
        labels: playlists.valueOrNull?.map((p) => p.name).toList() ??
            const ['F', 'R', 'M', 'H'],
        child: CustomScrollView(
          controller: _scrollController,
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
                  if (Platform.isAndroid)
                    IconButton(
                      tooltip: 'Import device playlists (MediaStore)',
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final entries =
                            await PlaybackChannel.instance.queryPlaylists();
                        if (entries == null || entries.isEmpty) return;
                        final created =
                            await MediaStorePlaylistImport.importAll(
                          ref.read(databaseProvider),
                          entries,
                        );
                        ref.invalidate(regularPlaylistsProvider);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              created.isEmpty
                                  ? 'No new device playlists to import'
                                  : 'Imported ${created.length} playlist'
                                      '${created.length == 1 ? '' : 's'}',
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.phone_android_rounded),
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
          const SliverToBoxAdapter(
            child: SectionHeader(
              title: 'Smart playlists',
              subtitle: 'Generated from your play history',
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverGrid.builder(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 2.35,
              ),
              itemCount: smartGridItems.length,
              itemBuilder: (context, idx) {
                final item = smartGridItems[idx];
                return Material(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push(item.$4),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Icon(item.$2, color: item.$3, size: 24),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.$1,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.only(top: 12),
              child: SectionHeader(title: 'Your playlists'),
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
                : SliverFixedExtentList.builder(
                    itemExtent: 72.0,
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
      child: SingleChildScrollView(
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
            leading: const Icon(Icons.cleaning_services_rounded),
            title: const Text('Remove duplicate songs'),
            subtitle: const Text('Keep the first copy of each track'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final removed = await actions.removeDuplicateSongs(playlist.id);
              if (context.mounted) Navigator.pop(context);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    removed == 0
                        ? 'No duplicates in ${playlist.name}'
                        : 'Removed $removed duplicate'
                            '${removed == 1 ? '' : 's'}',
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('Choose artwork'),
            subtitle: const Text('Use a custom cover for this playlist'),
            onTap: () async {
              final picked = await pickArtworkWithFilePicker();
              if (picked == null || !context.mounted) return;
              final path = await saveArtworkOverrideFile(
                picked,
                'playlist-${playlist.id}',
              );
              await actions.setArtworkOverride(
                'playlist',
                '${playlist.id}',
                path,
              );
              if (context.mounted) Navigator.pop(context);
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
                initialDirectory: ref.read(settingsProvider).playlistExportPath,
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
                initialDirectory: ref.read(settingsProvider).playlistExportPath,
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
      ),
    );
  }
}
