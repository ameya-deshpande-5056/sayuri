import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../cast/presentation/cast_button.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/engine_registry.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../../player/presentation/player_sheet.dart';
import '../../player/presentation/sliding_player_overlay.dart';
import 'selection.dart';

/// The root shell: drawer, expandable search, bottom navigation, mini player,
/// contextual selection toolbar and the speed-dial FAB.
class LibraryShell extends ConsumerStatefulWidget {
  const LibraryShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<LibraryShell> createState() => _LibraryShellState();
}

class _LibraryShellState extends ConsumerState<LibraryShell> {
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  bool _searching = false;

  static const _tabs = <String, (String, IconData, IconData)>{
    'home': ('Home', Icons.home_outlined, Icons.home_rounded),
    'songs': ('Songs', Icons.music_note_outlined, Icons.music_note_rounded),
    'albums': ('Albums', Icons.album_outlined, Icons.album_rounded),
    'artists': ('Artists', Icons.person_outline_rounded, Icons.person_rounded),
    'genres': ('Genres', Icons.category_outlined, Icons.category_rounded),
    'playlists': ('Playlists', Icons.queue_music_outlined, Icons.queue_music_rounded),
    'folders': ('Folders', Icons.folder_outlined, Icons.folder_rounded),
  };

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _stopSearch() {
    setState(() => _searching = false);
    _searchController.clear();
    ref.read(searchQueryProvider.notifier).state = '';
  }

  /// Closes playback before the activity is finished.
  ///
  /// Finishing the activity destroys the Flutter engine and shuts the Dart
  /// isolate down. media_kit keeps a libmpv wakeup callback per player and only
  /// clears it in `Player.dispose()`, so a player still alive at that moment
  /// calls the freed callback from its mpv thread and the VM aborts with
  /// "Callback invoked after it has been deleted" (media-kit#1477). Disposing
  /// here is the one exit path the app controls deterministically; Android
  /// finishes the activity without a Dart callback otherwise.
  Future<void> _leaveApp() async {
    try {
      await ref.read(playerControllerProvider.notifier).disposeController();
    } catch (_) {
      // A decoder that fails to close must still let the app exit.
    }
    await EngineRegistry.disposeAll();
    await SystemNavigator.pop();
  }

  Future<void> _playAll(List<Song> songs, {required bool shuffle}) async {
    if (songs.isEmpty) return;
    final list = List<Song>.of(songs);
    if (shuffle) list.shuffle();
    await ref.read(playerControllerProvider.notifier).playQueue(
          list,
          source: shuffle ? PlaybackSource.shuffle : PlaybackSource.library,
          shuffle: shuffle ? ShuffleMode.songs : ShuffleMode.off,
        );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final selection = ref.watch(selectionProvider);
    final chrome = ref.watch(chromeProvider);
    // A decoder is alive (a track is loaded or a scan is probing), so leaving
    // must close it first; see [_leaveApp].
    final hasDecoder =
        ref.watch(playerControllerProvider.select((s) => s.current != null)) ||
            ref.watch(scanControllerProvider.select((s) => s.running));
    final scheme = Theme.of(context).colorScheme;
    final currentIndex = widget.shell.currentIndex;
    final items = [
      for (final key in settings.bottomNavItems)
        if (_tabs.containsKey(key)) key,
    ];
    final tabs = items.isEmpty ? _tabs.keys.toList() : items;
    final currentBranchKey = _tabs.keys.elementAt(
      currentIndex.clamp(0, _tabs.length - 1),
    );
    final selectedNavIndex = tabs.indexOf(currentBranchKey);
    final activeKey =
        selectedNavIndex >= 0 ? tabs[selectedNavIndex] : currentBranchKey;

    return PopScope(
      canPop: !hasDecoder &&
          !selection.isNotEmpty &&
          widget.shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (selection.isNotEmpty) {
          ref.read(selectionProvider.notifier).clear();
          return;
        }
        if (widget.shell.currentIndex != 0) {
          widget.shell.goBranch(0);
          return;
        }
        unawaited(_leaveApp());
      },
      child: Scaffold(
        drawer: const SayuriDrawer(),
        onDrawerChanged: (open) => sayuriRouteObserver.isDrawerOpen.value = open,
        appBar: _searching ? _searchAppBar(context) : _appBar(context, activeKey),
        floatingActionButton: AnimatedScale(
          scale: chrome.fabVisible && selection.isEmpty && !_searching ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          child: IgnorePointer(
            ignoring: !chrome.fabVisible || selection.isNotEmpty || _searching,
            child: PlayerSpeedDial(
              onPlay: () async {
                final songs = await ref.read(allSongsProvider.future);
                await _playAll(songs, shuffle: false);
              },
              onShuffle: () async {
                final songs = await ref.read(allSongsProvider.future);
                await _playAll(songs, shuffle: true);
              },
            ),
          ),
        ),
        body: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  widget.shell,
                  if (_searching) Positioned.fill(child: _SearchOverlay(onClose: _stopSearch)),
                ],
              ),
            ),
            if (hasDecoder &&
                ref.watch(playerControllerProvider.select((s) => s.current != null)))
              const SizedBox(height: SlidingPlayerOverlayState.miniPlayerHeight),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: selectedNavIndex >= 0 ? selectedNavIndex : 0,
          onDestinationSelected: (index) {
            ref.read(chromeProvider.notifier).reset();
            widget.shell.goBranch(_branchFor(tabs[index]));
          },
          destinations: [
            for (final key in tabs)
              NavigationDestination(
                icon: Icon(_tabs[key]!.$2),
                selectedIcon: Icon(_tabs[key]!.$3),
                label: _tabs[key]!.$1,
              ),
          ],
        ),
        backgroundColor: scheme.surface,
      ),
    );
  }

  static int _branchFor(String key) =>
      _tabs.keys.toList().indexOf(key).clamp(0, _tabs.length - 1);

  PreferredSizeWidget _appBar(BuildContext context, String? key) {
    final selection = ref.watch(selectionProvider);
    final scan = ref.watch(scanControllerProvider);
    if (selection.isNotEmpty) return _selectionAppBar(context);
    final scheme = Theme.of(context).colorScheme;
    return AppBar(
      automaticallyImplyLeading: false,
      toolbarHeight: 64,
      titleSpacing: 16,
      title: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          height: 50,
          child: Row(
            children: [
              Builder(
                builder: (ctx) => IconButton(
                  tooltip: 'More',
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                  icon: Icon(Icons.menu_rounded, color: scheme.onSurface),
                ),
              ),
              Expanded(
                child: InkWell(
                  onTap: () => context.push('/search'),
                  child: Center(
                    child: Text(
                      scan.running
                          ? 'Scanning… ${(scan.fraction * 100).round()}%'
                          : 'Search your music',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ),
              ),
              if (scan.running)
                const Padding(
                  padding: EdgeInsets.only(right: 6),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              const CastButton(),
            ],
          ),
        ),
      ),
    );
  }

  PreferredSizeWidget _searchAppBar(BuildContext context) {
    return AppBar(
      leading: IconButton(
        onPressed: _stopSearch,
        icon: const Icon(Icons.arrow_back_rounded),
      ),
      titleSpacing: 0,
      title: TextField(
        controller: _searchController,
        focusNode: _searchFocus,
        autofocus: true,
        textInputAction: TextInputAction.search,
        decoration: const InputDecoration(
          hintText: 'Songs, albums, artists, genres…',
          border: InputBorder.none,
        ),
        onChanged: (value) =>
            ref.read(searchQueryProvider.notifier).state = value,
      ),
      actions: [
        if (_searchController.text.isNotEmpty)
          IconButton(
            onPressed: () {
              _searchController.clear();
              ref.read(searchQueryProvider.notifier).state = '';
            },
            icon: const Icon(Icons.close_rounded),
          ),
      ],
    );
  }

  PreferredSizeWidget _selectionAppBar(BuildContext context) {
    final selection = ref.watch(selectionProvider);
    final controller = ref.read(selectionProvider.notifier);
    final songsAsync = ref.watch(allSongsProvider);
    final songs = songsAsync.valueOrNull ?? const <Song>[];
    final selectedSongs = [
      for (final song in songs)
        if (selection.contains(song.id)) song,
    ];
    return AppBar(
      leading: IconButton(
        onPressed: controller.clear,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${selection.length} selected'),
      actions: [
        IconButton(
          tooltip: 'Select all',
          onPressed: () => controller.selectAll(songs.map((s) => s.id)),
          icon: const Icon(Icons.select_all_rounded),
        ),
        IconButton(
          tooltip: 'Play next',
          onPressed: () => ref
              .read(playerControllerProvider.notifier)
              .addToQueue(selectedSongs, next: true),
          icon: const Icon(Icons.playlist_play_rounded),
        ),
        IconButton(
          tooltip: 'Add to queue',
          onPressed: () => ref
              .read(playerControllerProvider.notifier)
              .addToQueue(selectedSongs),
          icon: const Icon(Icons.queue_music_rounded),
        ),
        IconButton(
          tooltip: 'Add to playlist',
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => AddToPlaylistDialog(
              songIds: selectedSongs.map((s) => s.id).toList(),
            ),
          ),
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        IconButton(
          tooltip: 'Edit tags',
          onPressed: selectedSongs.isEmpty
              ? null
              : () {
                  final ids = selectedSongs.map((s) => s.id).join(',');
                  controller.clear();
                  context.push(
                    selectedSongs.length == 1
                        ? '/tag-editor?song=${selectedSongs.first.id}'
                        : '/tag-editor?songs=$ids',
                  );
                },
          icon: const Icon(Icons.edit_note_rounded),
        ),
        IconButton(
          tooltip: 'Favourite',
          onPressed: () async {
            final actions = ref.read(libraryActionsProvider);
            for (final song in selectedSongs) {
              if (!song.isFavorite) await actions.toggleFavorite(song);
            }
            controller.clear();
          },
          icon: const Icon(Icons.favorite_border_rounded),
        ),
        IconButton(
          tooltip: 'Blacklist selected',
          onPressed: () async {
            final actions = ref.read(libraryActionsProvider);
            for (final song in selectedSongs) {
              await actions.setSongBlacklisted(song.path, true);
            }
            controller.clear();
          },
          icon: const Icon(Icons.block_rounded),
        ),
      ],
    );
  }
}

/// The left navigation drawer.
class SayuriDrawer extends ConsumerWidget {
  const SayuriDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final summary = ref.watch(librarySummaryProvider);
    final settings = ref.watch(settingsProvider);
    final text = Theme.of(context).textTheme;

    void go(String path) {
      Navigator.pop(context);
      context.push(path);
    }

    return Drawer(
      child: SafeArea(
        child: ListTileTheme(
          data: const ListTileThemeData(
            dense: true,
            visualDensity: VisualDensity.compact,
            contentPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 0),
          ),
          child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sayuri',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Your library, on your device',
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  summary.when(
                    data: (data) => Text(
                      '${data.songs} songs · ${data.albums} albums · '
                      '${data.artists} artists',
                      style: text.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    loading: () => const SizedBox(height: 14),
                    error: (_, __) => const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.category_rounded),
              title: const Text('Genres'),
              onTap: () {
                Navigator.pop(context);
                context.go('/genres');
              },
            ),
            ListTile(
              leading: const Icon(Icons.folder_rounded),
              title: const Text('Folders'),
              onTap: () {
                Navigator.pop(context);
                context.go('/folders');
              },
            ),
            ListTile(
              leading: const Icon(Icons.insights_rounded),
              title: const Text('Listening stats'),
              onTap: () => go('/stats'),
            ),
            ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('Equalizer'),
              subtitle: Text(
                '${settings.equalizerBands}-band · AutoEq',
                style: text.bodySmall,
              ),
              onTap: () => go('/equalizer'),
            ),
            ListTile(
              leading: const Icon(Icons.bedtime_rounded),
              title: const Text('Sleep timer'),
              onTap: () {
                Navigator.pop(context);
                showSleepTimerSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings_rounded),
              title: const Text('Settings'),
              onTap: () => go('/settings'),
            ),
            ListTile(
              leading: const Icon(Icons.backup_rounded),
              title: const Text('Backup & restore'),
              onTap: () => go('/backup'),
            ),
            ListTile(
              leading: const Icon(Icons.new_releases_outlined),
              title: const Text("What's new"),
              onTap: () => go('/changelog'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.info_outline_rounded),
              title: const Text('About Sayuri'),
              onTap: () => go('/about'),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _SearchOverlay extends ConsumerWidget {
  const _SearchOverlay({required this.onClose});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(searchQueryProvider);
    final results = ref.watch(searchResultsProvider);
    final scheme = Theme.of(context).colorScheme;
    final player = ref.read(playerControllerProvider.notifier);

    return Material(
      color: scheme.surface,
      child: query.trim().isEmpty
          ? const EmptyState(
              icon: Icons.search_rounded,
              title: 'Search your library',
              message: 'Find songs, albums, artists, genres and playlists instantly.',
            )
          : results.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Search failed',
                message: '$error',
              ),
              data: (data) {
                if (data.isEmpty) {
                  return EmptyState(
                    icon: Icons.search_off_rounded,
                    title: 'Nothing matches “$query”',
                    message: 'Try a different spelling or scan your library.',
                  );
                }
                final groups = <Widget>[];
                void header(String title) {
                  groups.add(Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                          ),
                    ),
                  ));
                }

                if (data.songs.isNotEmpty) {
                  header('Songs');
                  for (final song in data.songs.take(12)) {
                    groups.add(SongTile(
                      song: song,
                      onTap: () {
                        onClose();
                        player.playSong(song, context: data.songs);
                      },
                    ));
                  }
                }
                if (data.albums.isNotEmpty) {
                  header('Albums');
                  for (final album in data.albums) {
                    groups.add(ListTile(
                      leading: AlbumArtwork(
                        path: album.artworkPath,
                        label: album.name,
                        size: 44,
                        borderRadius: 8,
                      ),
                      title: Text(album.name),
                      subtitle: Text(album.artist),
                      onTap: () {
                        onClose();
                        context.push(
                          '/album?name=${Uri.encodeQueryComponent(album.name)}'
                          '&artist=${Uri.encodeQueryComponent(album.artist)}',
                        );
                      },
                    ));
                  }
                }
                if (data.artists.isNotEmpty) {
                  header('Artists');
                  for (final artist in data.artists) {
                    groups.add(ListTile(
                      leading: CircleAvatar(
                        backgroundColor: scheme.tertiaryContainer,
                        child: Icon(Icons.person_rounded, color: scheme.onTertiaryContainer),
                      ),
                      title: Text(artist.name),
                      subtitle: Text('${artist.songCount} songs'),
                      onTap: () {
                        onClose();
                        context.push('/artist?name=${Uri.encodeQueryComponent(artist.name)}');
                      },
                    ));
                  }
                }
                if (data.genres.isNotEmpty) {
                  header('Genres');
                  for (final genre in data.genres) {
                    groups.add(ListTile(
                      leading: const Icon(Icons.category_rounded),
                      title: Text(genre.name),
                      onTap: () {
                        onClose();
                        context.push('/genre?name=${Uri.encodeQueryComponent(genre.name)}');
                      },
                    ));
                  }
                }
                if (data.playlists.isNotEmpty) {
                  header('Playlists');
                  for (final playlist in data.playlists) {
                    groups.add(ListTile(
                      leading: const Icon(Icons.queue_music_rounded),
                      title: Text(playlist.name),
                      onTap: () {
                        onClose();
                        context.push('/playlist?id=${playlist.id}');
                      },
                    ));
                  }
                }
                return ListView(children: groups);
              },
            ),
    );
  }
}
