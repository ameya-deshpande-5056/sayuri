import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/presentation/song_details_sheet.dart';
import '../../share/data/share_service.dart';

/// Multi-select state shared by every library list.
class SelectionController extends StateNotifier<Set<int>> {
  SelectionController() : super(const {});

  bool get active => state.isNotEmpty;

  void toggle(int songId) {
    if (state.contains(songId)) {
      state = {...state}..remove(songId);
    } else {
      state = {...state, songId};
    }
  }

  void selectAll(Iterable<int> songIds) {
    state = {...state, ...songIds};
  }

  void replaceAll(Iterable<int> songIds) {
    state = songIds.toSet();
  }

  void clear() {
    if (state.isEmpty) return;
    state = const {};
  }
}

final selectionProvider =
    StateNotifierProvider<SelectionController, Set<int>>((ref) => SelectionController());

/// Unique key for selecting an [Album] across pages.
String albumSelectionKey(Album album) => '${album.name}\u0000${album.artist}';

/// Multi-select state for albums on [AlbumsPage].
class AlbumSelectionController extends StateNotifier<Set<String>> {
  AlbumSelectionController() : super(const {});

  bool get active => state.isNotEmpty;

  void toggle(String key) {
    if (state.contains(key)) {
      state = {...state}..remove(key);
    } else {
      state = {...state, key};
    }
  }

  void selectAll(Iterable<String> keys) {
    state = {...state, ...keys};
  }

  void clear() {
    if (state.isEmpty) return;
    state = const {};
  }
}

final albumSelectionProvider =
    StateNotifierProvider<AlbumSelectionController, Set<String>>(
  (ref) => AlbumSelectionController(),
);

/// Multi-select state for artists on [ArtistsPage].
class ArtistSelectionController extends StateNotifier<Set<String>> {
  ArtistSelectionController() : super(const {});

  bool get active => state.isNotEmpty;

  void toggle(String name) {
    if (state.contains(name)) {
      state = {...state}..remove(name);
    } else {
      state = {...state, name};
    }
  }

  void selectAll(Iterable<String> names) {
    state = {...state, ...names};
  }

  void clear() {
    if (state.isEmpty) return;
    state = const {};
  }
}

final artistSelectionProvider =
    StateNotifierProvider<ArtistSelectionController, Set<String>>(
  (ref) => ArtistSelectionController(),
);

/// The playlist a batch is being added to, chosen in the add dialog.
class AddToPlaylistDialog extends ConsumerWidget {
  const AddToPlaylistDialog({super.key, required this.songIds});

  final List<int> songIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playlists = ref.watch(regularPlaylistsProvider);
    final actions = ref.read(libraryActionsProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SectionHeader(
              title: 'Add to playlist',
              subtitle: '${songIds.length} song${songIds.length == 1 ? '' : 's'}',
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(Icons.add_rounded),
                    title: const Text('New playlist'),
                    onTap: () async {
                      final controller = TextEditingController();
                      final name = await showDialog<String>(
                        context: context,
                        builder: (context) => AlertDialog(
                          title: const Text('New playlist'),
                          content: TextField(
                            controller: controller,
                            autofocus: true,
                            decoration: const InputDecoration(
                              labelText: 'Name',
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () =>
                                  Navigator.pop(context, controller.text.trim()),
                              child: const Text('Create'),
                            ),
                          ],
                        ),
                      );
                      if (name == null || name.isEmpty) return;
                      final id = await actions.createPlaylist(name);
                      await actions.addToPlaylist(id, songIds);
                      if (context.mounted) Navigator.pop(context);
                    },
                  ),
                  const Divider(),
                  ...playlists.maybeWhen(
                    data: (items) => [
                      for (final playlist in items)
                        ListTile(
                          leading: const Icon(Icons.queue_music_rounded),
                          title: Text(playlist.name),
                          subtitle: Text('${playlist.songCount} songs'),
                          onTap: () async {
                            await actions.addToPlaylist(playlist.id, songIds);
                            if (context.mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Added to ${playlist.name}'),
                                ),
                              );
                            }
                          },
                        ),
                    ],
                    orElse: () => const [],
                    loading: () => const [
                      Padding(
                        padding: EdgeInsets.all(24),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The per-song action sheet.
class SongMenuSheet extends ConsumerWidget {
  const SongMenuSheet({
    super.key,
    required this.song,
    this.onRemove,
    this.removeLabel,
  });

  final Song song;
  final VoidCallback? onRemove;
  final String? removeLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);
    void close() => Navigator.pop(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Row(
              children: [
                AlbumArtwork(path: song.artworkPath, label: song.displayAlbum, size: 52),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        song.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        song.displayArtist,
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
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('Play next'),
            onTap: () {
              player.addToQueue([song], next: true);
              close();
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_add_rounded),
            title: const Text('Add to queue'),
            onTap: () {
              player.addToQueue([song]);
              close();
            },
          ),
          ListTile(
            leading: const Icon(Icons.queue_music_rounded),
            title: const Text('Add to playlist'),
            onTap: () {
              close();
              showModalBottomSheet<void>(
                context: context,
                showDragHandle: true,
                builder: (_) => AddToPlaylistDialog(songIds: [song.id]),
              );
            },
          ),
          ListTile(
            leading: Icon(
              song.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
            ),
            title: Text(song.isFavorite ? 'Remove from favourites' : 'Add to favourites'),
            onTap: () {
              actions.toggleFavorite(song);
              close();
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_note_rounded),
            title: const Text('Edit tags'),
            onTap: () {
              close();
              context.push('/tag-editor?song=${song.id}');
            },
          ),
          ListTile(
            leading: const Icon(Icons.lyrics_rounded),
            title: const Text('Edit lyrics'),
            onTap: () {
              close();
              context.push('/lyrics-editor?song=${song.id}');
            },
          ),
          ListTile(
            leading: const Icon(Icons.info_outline_rounded),
            title: const Text('Song details'),
            onTap: () {
              close();
              showSongDetailsSheet(context, song);
            },
          ),
          ListTile(
            leading: const Icon(Icons.album_outlined),
            title: const Text('Go to album'),
            onTap: () {
              close();
              context.push(
                '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.ios_share_rounded),
            title: const Text('Share song'),
            subtitle: const Text('Send the audio file to another app'),
            onTap: () {
              close();
              ref.read(shareServiceProvider).songFile(song);
            },
          ),
          ListTile(
            leading: Icon(
              Icons.delete_forever_rounded,
              color: Theme.of(context).colorScheme.error,
            ),
            title: Text(
              'Delete from device',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            subtitle: const Text('Remove the audio file from storage'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final confirmed = await confirm(
                context,
                title: 'Delete “${song.title}”?',
                message: 'The file is removed from this device. This cannot be '
                    'undone.',
                action: 'Delete',
              );
              if (!confirmed) return;
              if (context.mounted) Navigator.pop(context);
              final report = await actions.deleteFromDevice([song]);
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    report.hasFailures
                        ? 'Could not delete: ${report.failed.first.error}'
                        : 'Deleted ${song.title}',
                  ),
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.block_rounded),
            title: const Text('Blacklist song'),
            subtitle: const Text('Hide from library and skip during scans'),
            onTap: () async {
              close();
              await actions.setSongBlacklisted(song.path, true);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('Blacklisted ${song.title}'),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () =>
                          actions.setSongBlacklisted(song.path, false),
                    ),
                  ),
                );
              }
            },
          ),
          if (onRemove != null)
            ListTile(
              leading: const Icon(Icons.remove_circle_outline_rounded),
              title: Text(removeLabel ?? 'Remove'),
              onTap: () {
                onRemove!();
                close();
              },
            ),
        ],
      ), // Column closed
    ), // SingleChildScrollView closed
    );
  }
}

