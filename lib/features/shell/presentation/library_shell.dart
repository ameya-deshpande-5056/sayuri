import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../../l10n/l10n.dart';
import '../../cast/presentation/cast_button.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../../core/layout/breakpoints.dart';
import '../../player/presentation/player_sheet.dart';
import '../../player/presentation/queue_sheet.dart';
import '../../player/presentation/sliding_player_overlay.dart';
import '../../share/data/share_service.dart';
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
  /// Nav labels come from the ARB catalogue (G16); the key is the route name.
  static String _navLabel(BuildContext context, String key) {
    final l10n = l10nFor(context);
    return switch (key) {
      'home' => l10n.navHome,
      'songs' => l10n.navSongs,
      'albums' => l10n.navAlbums,
      'artists' => l10n.navArtists,
      'genres' => l10n.navGenres,
      'playlists' => l10n.navPlaylists,
      'folders' => l10n.navFolders,
      _ => key,
    };
  }

  static const _tabs = <String, (String, IconData, IconData)>{
    'home': ('Home', Icons.home_outlined, Icons.home_rounded),
    'songs': ('Songs', Icons.music_note_outlined, Icons.music_note_rounded),
    'albums': ('Albums', Icons.album_outlined, Icons.album_rounded),
    'artists': ('Artists', Icons.person_outline_rounded, Icons.person_rounded),
    'genres': ('Genres', Icons.category_outlined, Icons.category_rounded),
    'playlists': ('Playlists', Icons.queue_music_outlined, Icons.queue_music_rounded),
    'folders': ('Folders', Icons.folder_outlined, Icons.folder_rounded),
  };

  /// Moves the task to the background on Android instead of finishing the
  /// activity or killing playback when the user presses Back at root.
  Future<void> _moveToBackground() async {
    if (!Platform.isAndroid) return;
    try {
      await const MethodChannel('com.sayuri/playback')
          .invokeMethod<void>('moveTaskToBack');
    } catch (_) {
      // Ignore if platform channel is unavailable in tests.
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final selection = ref.watch(selectionProvider);
    final albumSelection = ref.watch(albumSelectionProvider);
    final artistSelection = ref.watch(artistSelectionProvider);
    final hasSong =
        ref.watch(playerControllerProvider.select((s) => s.current != null));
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

    final size = MediaQuery.sizeOf(context);
    final isTabletOrWide = isTabletOrWideSize(
      shortestSide: size.shortestSide,
      width: size.width,
    );

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (sayuriOverlayKey.currentState?.isExpanded == true) {
          sayuriOverlayKey.currentState?.collapse();
          return;
        }
        if (selection.isNotEmpty) {
          ref.read(selectionProvider.notifier).clear();
          return;
        }
        if (albumSelection.isNotEmpty) {
          ref.read(albumSelectionProvider.notifier).clear();
          return;
        }
        if (artistSelection.isNotEmpty) {
          ref.read(artistSelectionProvider.notifier).clear();
          return;
        }
        if (widget.shell.currentIndex != 0) {
          widget.shell.goBranch(0);
          return;
        }
        unawaited(_moveToBackground());
      },
      child: Scaffold(
        drawer: const SayuriDrawer(),
        onDrawerChanged: (open) => sayuriRouteObserver.isDrawerOpen.value = open,
        appBar: _appBar(context, activeKey),
        body: Row(
          children: [
            if (isTabletOrWide)
              LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minHeight: constraints.maxHeight),
                    child: IntrinsicHeight(
                      child: NavigationRail(
                        selectedIndex:
                            selectedNavIndex >= 0 ? selectedNavIndex : 0,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (index) {
                          ref.read(chromeProvider.notifier).reset();
                          widget.shell.goBranch(_branchFor(tabs[index]));
                        },
                        destinations: [
                          for (final key in tabs)
                            NavigationRailDestination(
                              icon: Icon(_tabs[key]!.$2),
                              selectedIcon: Icon(_tabs[key]!.$3),
                              label: Text(_navLabel(context, key)),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (isTabletOrWide) const VerticalDivider(width: 1, thickness: 1),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: widget.shell),
                  if (hasSong)
                    const SizedBox(
                      height: SlidingPlayerOverlayState.miniPlayerHeight,
                    ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: isTabletOrWide
            ? null
            : NavigationBar(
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
                      label: _navLabel(context, key),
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
    final albumSelection = ref.watch(albumSelectionProvider);
    final artistSelection = ref.watch(artistSelectionProvider);
    final scan = ref.watch(scanControllerProvider);
    if (selection.isNotEmpty) return _selectionAppBar(context);
    if (albumSelection.isNotEmpty) return _albumSelectionAppBar(context);
    if (artistSelection.isNotEmpty) return _artistSelectionAppBar(context);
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
          onPressed: () {
            ref
                .read(playerControllerProvider.notifier)
                .addToQueue(selectedSongs, next: true);
            controller.clear();
          },
          icon: const Icon(Icons.playlist_play_rounded),
        ),
        IconButton(
          tooltip: 'Add to queue',
          onPressed: () {
            ref
                .read(playerControllerProvider.notifier)
                .addToQueue(selectedSongs);
            controller.clear();
          },
          icon: const Icon(Icons.queue_music_rounded),
        ),
        IconButton(
          tooltip: 'Add to playlist',
          onPressed: () {
            final ids = selectedSongs.map((s) => s.id).toList();
            controller.clear();
            showModalBottomSheet<void>(
              context: context,
              showDragHandle: true,
              builder: (_) => AddToPlaylistDialog(songIds: ids),
            );
          },
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        IconButton(
          tooltip: 'Edit tags',
          onPressed: selectedSongs.isEmpty
              ? null
              : () {
                  final ids = selectedSongs.map((s) => s.id).toList();
                  controller.clear();
                  context.push(
                    ids.length == 1
                        ? '/tag-editor?song=${ids.first}'
                        : '/tag-editor?songs=${ids.join(',')}',
                  );
                },
          icon: const Icon(Icons.edit_note_rounded),
        ),
        IconButton(
          tooltip: 'Favourite',
          onPressed: selectedSongs.isEmpty
              ? null
              : () async {
                  final toFavorite =
                      selectedSongs.where((s) => !s.isFavorite).toList();
                  if (toFavorite.isNotEmpty) {
                    await ref
                        .read(libraryActionsProvider)
                        .setFavorites(toFavorite, true);
                  }
                  controller.clear();
                },
          icon: const Icon(Icons.favorite_border_rounded),
        ),
        IconButton(
          tooltip: 'Blacklist selected',
          onPressed: selectedSongs.isEmpty
              ? null
              : () async {
                  final paths = [for (final s in selectedSongs) s.path];
                  final actions = ref.read(libraryActionsProvider);
                  final messenger = ScaffoldMessenger.of(context);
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
                },
          icon: const Icon(Icons.block_rounded),
        ),
        IconButton(
          tooltip: 'Delete from device',
          onPressed: selectedSongs.isEmpty
              ? null
              : () async {
                  final targets = List<Song>.of(selectedSongs);
                  final messenger = ScaffoldMessenger.of(context);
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
                  final report = await ref
                      .read(libraryActionsProvider)
                      .deleteFromDevice(targets);
                  messenger.showSnackBar(
                    SnackBar(
                      content: Text(
                        report.hasFailures
                            ? 'Deleted ${report.deleted}/${targets.length} (${report.failed.first.error})'
                            : 'Deleted ${report.deleted} song${report.deleted == 1 ? '' : 's'}',
                      ),
                    ),
                  );
                },
          icon: const Icon(Icons.delete_forever_rounded),
        ),
      ],
    );
  }

  PreferredSizeWidget _albumSelectionAppBar(BuildContext context) {
    final selection = ref.watch(albumSelectionProvider);
    final controller = ref.read(albumSelectionProvider.notifier);
    final albums = ref.watch(allAlbumsProvider).valueOrNull ?? const <Album>[];
    final selectedAlbums = [
      for (final album in albums)
        if (selection.contains(albumSelectionKey(album))) album,
    ];

    Future<List<Song>> resolveSongs() async {
      final ids = <int>[
        for (final album in selectedAlbums) ...album.songIds,
      ];
      if (ids.isEmpty) return const [];
      return ref.read(databaseProvider).songsByIds(ids);
    }

    return AppBar(
      leading: IconButton(
        tooltip: 'Clear selection',
        onPressed: controller.clear,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${selectedAlbums.length} selected'),
      actions: [
        IconButton(
          tooltip: 'Play next',
          onPressed: selectedAlbums.isEmpty
              ? null
              : () async {
                  final songs = await resolveSongs();
                  if (songs.isNotEmpty) {
                    ref
                        .read(playerControllerProvider.notifier)
                        .addToQueue(songs, next: true);
                  }
                  controller.clear();
                },
          icon: const Icon(Icons.playlist_play_rounded),
        ),
        IconButton(
          tooltip: 'Add to queue',
          onPressed: selectedAlbums.isEmpty
              ? null
              : () async {
                  final songs = await resolveSongs();
                  if (songs.isNotEmpty) {
                    ref
                        .read(playerControllerProvider.notifier)
                        .addToQueue(songs);
                  }
                  controller.clear();
                },
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'More actions',
          onSelected: (value) async {
            if (value == 'select_all') {
              controller.selectAll(albums.map(albumSelectionKey));
              return;
            }
            if (selectedAlbums.isEmpty) return;
            final messenger = ScaffoldMessenger.of(context);
            final actions = ref.read(libraryActionsProvider);
            switch (value) {
              case 'add_playlist':
                final songs = await resolveSongs();
                controller.clear();
                if (!context.mounted || songs.isEmpty) return;
                await showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => AddToPlaylistDialog(
                    songIds: [for (final s in songs) s.id],
                  ),
                );
              case 'share':
                final songs = await resolveSongs();
                controller.clear();
                if (songs.isNotEmpty) {
                  await ref.read(shareServiceProvider).songFiles(songs);
                }
              case 'blacklist':
                final songs = await resolveSongs();
                final paths = [for (final s in songs) s.path];
                controller.clear();
                if (paths.isEmpty) return;
                await actions.setSongsBlacklisted(paths, true);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      'Blacklisted ${selectedAlbums.length} album${selectedAlbums.length == 1 ? '' : 's'}',
                    ),
                    action: SnackBarAction(
                      label: 'Undo',
                      onPressed: () =>
                          actions.setSongsBlacklisted(paths, false),
                    ),
                  ),
                );
              case 'delete':
                final songs = await resolveSongs();
                if (!context.mounted || songs.isEmpty) return;
                final confirmed = await confirm(
                  context,
                  title:
                      'Delete ${selectedAlbums.length} album${selectedAlbums.length == 1 ? '' : 's'}?',
                  message:
                      '${songs.length} audio file${songs.length == 1 ? '' : 's'} will be removed from this device. This cannot be undone.',
                  action: 'Delete',
                );
                if (!confirmed) return;
                controller.clear();
                final report = await actions.deleteFromDevice(songs);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      report.hasFailures
                          ? 'Deleted ${report.deleted}/${songs.length} (${report.failed.first.error})'
                          : 'Deleted ${report.deleted} song${report.deleted == 1 ? '' : 's'}',
                    ),
                  ),
                );
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'add_playlist',
              child: Text('Add to playlist'),
            ),
            PopupMenuItem(value: 'share', child: Text('Share')),
            PopupMenuItem(value: 'select_all', child: Text('Select all')),
            PopupMenuItem(value: 'blacklist', child: Text('Blacklist')),
            PopupMenuItem(
              value: 'delete',
              child: Text('Delete from device'),
            ),
          ],
        ),
      ],
    );
  }

  PreferredSizeWidget _artistSelectionAppBar(BuildContext context) {
    final selection = ref.watch(artistSelectionProvider);
    final controller = ref.read(artistSelectionProvider.notifier);
    final artists = ref.watch(allArtistsProvider).valueOrNull ?? const <Artist>[];
    final selectedNames = [
      for (final artist in artists)
        if (selection.contains(artist.name)) artist.name,
    ];

    Future<List<Song>> resolveSongs() async {
      final seen = <int>{};
      final out = <Song>[];
      for (final name in selectedNames) {
        final songs = await ref.read(artistSongsProvider(name).future);
        for (final song in songs) {
          if (seen.add(song.id)) out.add(song);
        }
      }
      return out;
    }

    return AppBar(
      leading: IconButton(
        tooltip: 'Clear selection',
        onPressed: controller.clear,
        icon: const Icon(Icons.close_rounded),
      ),
      title: Text('${selectedNames.length} selected'),
      actions: [
        IconButton(
          tooltip: 'Play next',
          onPressed: selectedNames.isEmpty
              ? null
              : () async {
                  final songs = await resolveSongs();
                  if (songs.isNotEmpty) {
                    ref
                        .read(playerControllerProvider.notifier)
                        .addToQueue(songs, next: true);
                  }
                  controller.clear();
                },
          icon: const Icon(Icons.playlist_play_rounded),
        ),
        IconButton(
          tooltip: 'Add to queue',
          onPressed: selectedNames.isEmpty
              ? null
              : () async {
                  final songs = await resolveSongs();
                  if (songs.isNotEmpty) {
                    ref
                        .read(playerControllerProvider.notifier)
                        .addToQueue(songs);
                  }
                  controller.clear();
                },
          icon: const Icon(Icons.playlist_add_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'More actions',
          onSelected: (value) async {
            if (value == 'select_all') {
              controller.selectAll(artists.map((a) => a.name));
              return;
            }
            if (selectedNames.isEmpty) return;
            final messenger = ScaffoldMessenger.of(context);
            final actions = ref.read(libraryActionsProvider);
            switch (value) {
              case 'add_playlist':
                final songs = await resolveSongs();
                controller.clear();
                if (!context.mounted || songs.isEmpty) return;
                await showModalBottomSheet<void>(
                  context: context,
                  showDragHandle: true,
                  builder: (_) => AddToPlaylistDialog(
                    songIds: [for (final s in songs) s.id],
                  ),
                );
              case 'share':
                final songs = await resolveSongs();
                controller.clear();
                if (songs.isNotEmpty) {
                  await ref.read(shareServiceProvider).songFiles(songs);
                }
              case 'delete':
                final songs = await resolveSongs();
                if (!context.mounted || songs.isEmpty) return;
                final confirmed = await confirm(
                  context,
                  title:
                      'Delete ${selectedNames.length} artist${selectedNames.length == 1 ? '' : 's'}?',
                  message:
                      '${songs.length} audio file${songs.length == 1 ? '' : 's'} will be removed from this device. This cannot be undone.',
                  action: 'Delete',
                );
                if (!confirmed) return;
                controller.clear();
                final report = await actions.deleteFromDevice(songs);
                messenger.showSnackBar(
                  SnackBar(
                    content: Text(
                      report.hasFailures
                          ? 'Deleted ${report.deleted}/${songs.length} (${report.failed.first.error})'
                          : 'Deleted ${report.deleted} song${report.deleted == 1 ? '' : 's'}',
                    ),
                  ),
                );
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'add_playlist',
              child: Text('Add to playlist'),
            ),
            PopupMenuItem(value: 'share', child: Text('Share')),
            PopupMenuItem(value: 'select_all', child: Text('Select all')),
            PopupMenuItem(
              value: 'delete',
              child: Text('Delete from device'),
            ),
          ],
        ),
      ],
    );
  }
}

/// The left navigation drawer (Oto `C0852e` / `layout/ij` / `layout/eo`).
class SayuriDrawer extends ConsumerWidget {
  const SayuriDrawer({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final summary = ref.watch(librarySummaryProvider);
    final settings = ref.watch(settingsProvider);
    final playerState = ref.watch(playerControllerProvider);
    final text = Theme.of(context).textTheme;
    final width = math.min(360.0, MediaQuery.sizeOf(context).width - 56.0);
    String currentLocation = '';
    try {
      currentLocation = GoRouterState.of(context).uri.path;
    } catch (_) {}

    void go(String path) {
      Navigator.pop(context);
      context.push(path);
    }

    Widget item({
      required IconData icon,
      required String label,
      String? subtitle,
      int? count,
      bool active = false,
      required VoidCallback onTap,
    }) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          selected: active,
          selectedTileColor: scheme.secondaryContainer.withValues(alpha: 0.72),
          selectedColor: scheme.onSecondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          leading: Icon(icon),
          title: Text(
            label,
            style: TextStyle(
              fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
          subtitle: subtitle == null ? null : Text(subtitle, style: text.bodySmall),
          trailing: count != null && count > 0
              ? Text(
                  '$count',
                  style: text.labelMedium?.copyWith(
                    color: active
                        ? scheme.onSecondaryContainer
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                )
              : null,
          onTap: onTap,
        ),
      );
    }

    final currentSong = playerState.current;
    final songCount = summary.valueOrNull?.songs;
    final folderCount = ref.watch(folderTreeProvider).valueOrNull?.length;
    final queueCount = playerState.queue.length;

    return Drawer(
      width: width,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.horizontal(right: Radius.circular(28)),
      ),
      child: SafeArea(
        child: ListTileTheme(
          data: const ListTileThemeData(
            dense: true,
            visualDensity: VisualDensity(horizontal: 0, vertical: -3),
            contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 0),
          ),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 12),
            children: [
              if (currentSong != null)
                InkWell(
                  onTap: () {
                    Navigator.pop(context);
                    sayuriOverlayKey.currentState?.expand();
                  },
                  child: SizedBox(
                    height: 124,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ImageFiltered(
                          imageFilter:
                              ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                          child: AlbumArtwork(
                            path: currentSong.artworkPath,
                            label: currentSong.displayAlbum,
                            size: width,
                            borderRadius: 0,
                          ),
                        ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.35),
                                Colors.black.withValues(alpha: 0.72),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AlbumArtwork(
                                path: currentSong.artworkPath,
                                label: currentSong.displayAlbum,
                                size: 56,
                                borderRadius: 12,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      currentSong.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.titleMedium?.copyWith(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      currentSong.displayArtist,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.bodySmall?.copyWith(
                                        color: Colors.white
                                            .withValues(alpha: 0.82),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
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
              const Divider(height: 1),
              const SizedBox(height: 4),
              item(
                icon: Icons.library_music_rounded,
                label: 'Library',
                count: songCount,
                active: currentLocation == '/home' ||
                    currentLocation == '/songs' ||
                    currentLocation == '/albums' ||
                    currentLocation == '/artists' ||
                    currentLocation == '/playlists',
                onTap: () {
                  Navigator.pop(context);
                  context.go('/home');
                },
              ),
              item(
                icon: Icons.category_rounded,
                label: 'Genres',
                active: currentLocation == '/genres',
                onTap: () {
                  Navigator.pop(context);
                  context.go('/genres');
                },
              ),
              item(
                icon: Icons.folder_rounded,
                label: 'Folders',
                count: folderCount,
                active: currentLocation == '/folders',
                onTap: () {
                  Navigator.pop(context);
                  context.go('/folders');
                },
              ),
              item(
                icon: Icons.queue_music_rounded,
                label: 'Playing queue',
                count: queueCount,
                onTap: () {
                  Navigator.pop(context);
                  showQueueSheet(context);
                },
              ),
              const Divider(height: 8),
              item(
                icon: Icons.equalizer_rounded,
                label: 'Equalizer',
                subtitle: '${settings.equalizerBands}-band · AutoEq',
                active: currentLocation == '/equalizer',
                onTap: () => go('/equalizer'),
              ),
              item(
                icon: Icons.insights_rounded,
                label: 'Listening stats',
                active: currentLocation == '/stats',
                onTap: () => go('/stats'),
              ),
              item(
                icon: Icons.bedtime_rounded,
                label: 'Sleep timer',
                onTap: () {
                  Navigator.pop(context);
                  showSleepTimerSheet(context);
                },
              ),
              item(
                icon: Icons.refresh_rounded,
                label: 'Scan media',
                onTap: () {
                  Navigator.pop(context);
                  unawaited(ref.read(scanControllerProvider.notifier).scanAll());
                },
              ),
              const Divider(height: 8),
              item(
                icon: Icons.settings_rounded,
                label: 'Settings',
                active: currentLocation.startsWith('/settings'),
                onTap: () => go('/settings'),
              ),
              item(
                icon: Icons.backup_rounded,
                label: 'Backup & restore',
                active: currentLocation == '/backup',
                onTap: () => go('/backup'),
              ),
              item(
                icon: Icons.new_releases_outlined,
                label: "What's new",
                active: currentLocation == '/changelog',
                onTap: () => go('/changelog'),
              ),
              item(
                icon: Icons.info_outline_rounded,
                label: 'About Sayuri',
                active: currentLocation == '/about',
                onTap: () => go('/about'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
