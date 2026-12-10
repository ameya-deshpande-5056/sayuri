import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../albums/presentation/album_detail_page.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../shell/presentation/collection_menus.dart';
import '../../shell/presentation/selection.dart';
import 'playlists_page.dart';

/// A user playlist or one of the built-in smart playlists.
class PlaylistDetailPage extends ConsumerWidget {
  const PlaylistDetailPage({super.key, this.playlistId, this.smart});

  final int? playlistId;
  final SmartPlaylist? smart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final smartPlaylist = smart ?? _smartFromId(playlistId);
    if (smartPlaylist != null) {
      return _SmartPlaylistView(playlist: smartPlaylist);
    }
    final id = playlistId ?? -1;
    final playlists = ref.watch(regularPlaylistsProvider);
    final playlist = playlists.valueOrNull?.where((p) => p.id == id).toList();
    final current = (playlist == null || playlist.isEmpty) ? null : playlist.first;
    final songs = ref.watch(playlistSongsProvider(id));
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);
    final selection = ref.watch(selectionProvider);
    final songList = songs.valueOrNull ?? const <Song>[];
    final selecting = selection.isNotEmpty &&
        songList.any((s) => selection.contains(s.id));

    return Scaffold(
      appBar: selecting
          ? SelectionScopeAppBar(
              songs: songList,
              onRemoveSelected: (selected) async {
                for (final song in selected) {
                  await actions.removeFromPlaylist(id, song.id);
                }
              },
            )
          : AppBar(
              title: Text(current?.name ?? (songs.valueOrNull?.isNotEmpty ?? false
                  ? 'Playlist'
                  : 'Playlist')),
              actions: [
                if (current != null)
                  IconButton(
                    tooltip: current.isFavorite ? 'Unpin' : 'Pin to home',
                    onPressed: () =>
                        actions.favoritePlaylist(id, !current.isFavorite),
                    icon: Icon(
                      current.isFavorite
                          ? Icons.push_pin_rounded
                          : Icons.push_pin_outlined,
                    ),
                  ),
                if (current != null)
                  IconButton(
                    tooltip: 'Playlist options',
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      builder: (_) => PlaylistMenu(
                        playlist: current,
                        onDeleted: () => Navigator.pop(context),
                      ),
                    ),
                    icon: const Icon(Icons.more_vert_rounded),
                  ),
              ],
            ),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not open playlist',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.queue_music_outlined,
              title: 'This playlist is empty',
              message: 'Long-press any song and choose “Add to playlist”.',
            );
          }
          final total = list.fold(Duration.zero, (t, s) => t + s.duration);
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: DetailHeader(
                  title: current?.name ?? 'Playlist',
                  subtitle: current?.description ?? 'Your playlist',
                  artworkPath: list.first.artworkPath,
                  trailingText:
                      '${plural(list.length, 'song')} · ${formatTotalDuration(total)}',
                  onPlay: () => player.playQueue(
                    list,
                    source: PlaybackSource(current?.name ?? 'Playlist'),
                  ),
                  onShuffle: () async {
                    await player.playQueue(
                      List<Song>.of(list)..shuffle(),
                      source: PlaybackSource(current?.name ?? 'Playlist'),
                      shuffle: ShuffleMode.songs,
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: _ReorderableSongs(
                  songs: list,
                  playlistId: id,
                  onReorder: (ids) => actions.reorderPlaylist(id, ids),
                  onRemove: (song) => actions.removeFromPlaylist(id, song.id),
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    );
  }

  /// The Favourites entry point is a sentinel id, not a stored playlist.
  static SmartPlaylist? _smartFromId(int? id) =>
      id == Playlist.favoritesPlaylistId ? SmartPlaylist.favorites : null;
}

class _SmartPlaylistView extends ConsumerWidget {
  const _SmartPlaylistView({required this.playlist});

  final SmartPlaylist playlist;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final songs = ref.watch(smartPlaylistSongsProvider(playlist));
    final player = ref.read(playerControllerProvider.notifier);
    final selection = ref.watch(selectionProvider);
    final selectionController = ref.read(selectionProvider.notifier);
    final songList = songs.valueOrNull ?? const <Song>[];
    final selecting = selection.isNotEmpty &&
        songList.any((s) => selection.contains(s.id));
    return Scaffold(
      appBar: selecting
          ? SelectionScopeAppBar(songs: songList)
          : AppBar(title: Text(playlist.label)),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not build this playlist',
          message: '$error',
        ),
        data: (list) {
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: 'Nothing here yet',
              message: 'Keep listening and this smart playlist fills itself.',
            );
          }
          final total = list.fold(Duration.zero, (t, s) => t + s.duration);
          return ListView.builder(
            itemCount: list.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${plural(list.length, 'song')} · ${formatTotalDuration(total)}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            Text(
                              'Smart playlist, updated as you listen',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => player.playQueue(
                          list,
                          source: PlaybackSource(playlist.label),
                        ),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Play'),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Shuffle',
                        onPressed: () => player.playQueue(
                          List<Song>.of(list)..shuffle(),
                          source: PlaybackSource(playlist.label),
                          shuffle: ShuffleMode.songs,
                        ),
                        icon: const Icon(Icons.shuffle_rounded),
                      ),
                    ],
                  ),
                );
              }
              final song = list[index - 1];
              final selected = selection.contains(song.id);
              return SongTile(
                song: song,
                index: index - 1,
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
          );
        },
      ),
    );
  }
}

class _ReorderableSongs extends ConsumerWidget {
  const _ReorderableSongs({
    required this.songs,
    required this.playlistId,
    required this.onReorder,
    required this.onRemove,
  });

  final List<Song> songs;
  final int playlistId;
  final Future<void> Function(List<int> songIds) onReorder;
  final Future<void> Function(Song song) onRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final player = ref.read(playerControllerProvider.notifier);
    final selection = ref.watch(selectionProvider);
    final selectionController = ref.read(selectionProvider.notifier);
    final selecting = selection.isNotEmpty &&
        songs.any((s) => selection.contains(s.id));
    return ReorderableListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: songs.length,
      onReorder: (oldIndex, newIndex) {
        final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
        final ids = songs.map((s) => s.id).toList();
        final moved = ids.removeAt(oldIndex);
        ids.insert(target, moved);
        onReorder(ids);
      },
      itemBuilder: (context, index) {
        final song = songs[index];
        final selected = selection.contains(song.id);
        return ReorderableDragStartListener(
          key: ValueKey('playlist-$playlistId-${song.id}'),
          index: index,
          child: SongTile(
            song: song,
            index: index,
            selectionMode: selecting,
            selected: selected,
            onLongPress: () => selectionController.toggle(song.id),
            onTap: () {
              if (selecting) {
                selectionController.toggle(song.id);
              } else {
                player.playSong(song, context: songs);
              }
            },
            trailing: selecting
                ? null
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Remove from playlist',
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                        onPressed: () => onRemove(song),
                      ),
                      const Icon(Icons.drag_handle_rounded),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
