import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';

/// The folder browser entry point: scan roots and the folder tree.
class FoldersPage extends ConsumerWidget {
  const FoldersPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = ref.watch(folderTreeProvider);
    final scan = ref.watch(scanControllerProvider);
    final summary = ref.watch(librarySummaryProvider);

    return ScrollAware(
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Folders',
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                        Text(
                          scan.running
                              ? 'Scanning… ${(scan.fraction * 100).round()}%'
                              : 'Browsing music on this device',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<CollectionSort>(
                    tooltip: 'Sort',
                    initialValue: ref.watch(folderSortProvider),
                    onSelected: (value) =>
                        ref.read(sortActionsProvider).folders(value),
                    itemBuilder: (_) => [
                      for (final value in CollectionSort.values)
                        PopupMenuItem(value: value, child: Text(value.label)),
                    ],
                    icon: const Icon(Icons.sort_rounded),
                  ),
                  IconButton(
                    tooltip: 'Choose folders',
                    onPressed: () => context.push('/settings/library'),
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.search_rounded),
                      title: const Text('Rescan library'),
                      subtitle: scan.lastResult == null
                          ? const Text('Read tags, durations and artwork')
                          : Text(scan.lastResult!.describe()),
                      trailing: scan.running
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.chevron_right_rounded),
                      onTap: scan.running
                          ? null
                          : () =>
                              ref.read(scanControllerProvider.notifier).scanAll(),
                    ),
                    summary.maybeWhen(
                      data: (data) => ListTile(
                        leading: const Icon(Icons.library_music_rounded),
                        title: Text('${data.songs} indexed songs'),
                        subtitle: Text(
                          data.formats.isEmpty
                              ? 'No formats yet'
                              : data.formats.join(' · '),
                        ),
                      ),
                      orElse: () => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
            ),
          ),
          tree.when(
            loading: () => const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.folder_outlined,
                title: 'Could not read folders',
                message: '$error',
              ),
            ),
            data: (folders) {
              final topLevel = folders
                  .where((folder) => !folders.any(
                        (other) =>
                            other.path != folder.path &&
                            folder.path.startsWith('${other.path}/'),
                      ))
                  .toList();
              return SliverList.builder(
                itemCount: topLevel.isEmpty ? 1 : topLevel.length,
                itemBuilder: (context, index) {
                  if (topLevel.isEmpty) {
                    return EmptyState(
                      icon: Icons.folder_off_outlined,
                      title: 'No music folders',
                      message:
                          'Pick a folder in Settings → Library, or copy music '
                          'into your device’s Music folder and rescan.',
                      action: FilledButton(
                        onPressed: () => context.push('/settings/library'),
                        child: const Text('Choose folders'),
                      ),
                    );
                  }
                  final folder = topLevel[index];
                  return _FolderRow(folder: folder, topLevel: true);
                },
              );
            },
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 96)),
        ],
      ),
    );
  }

}

class _FolderRow extends ConsumerWidget {
  const _FolderRow({required this.folder, this.topLevel = false});

  final LibraryFolder folder;
  final bool topLevel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ListTile(
      leading: Icon(
        topLevel ? Icons.folder_open_rounded : Icons.folder_rounded,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(folder.name.isEmpty ? folder.path : folder.name),
      subtitle: Text(
        '${folder.songCount} songs'
        '${folder.childCount == 0 ? '' : ' · ${folder.childCount} folders'}',
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (topLevel)
            IconButton(
              tooltip: 'Play folder',
              onPressed: () async {
                final songs = await ref.read(folderSongsProvider(folder.path).future);
                if (songs.isEmpty) return;
                await ref.read(playerControllerProvider.notifier).playQueue(
                      songs,
                      source: PlaybackSource(folder.name, icon: 'folder'),
                    );
              },
              icon: const Icon(Icons.play_arrow_rounded),
            ),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'blacklist') {
                await ref
                    .read(libraryActionsProvider)
                    .setFolderBlacklisted(folder.path, true);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'blacklist',
                child: Text('Blacklist folder'),
              ),
            ],
          ),
        ],
      ),
      onTap: () => context.push(
        '/folder?path=${Uri.encodeQueryComponent(folder.path)}',
      ),
    );
  }
}

/// A single folder, with breadcrumbs, subfolders and its songs.
class FolderBrowserPage extends ConsumerWidget {
  const FolderBrowserPage({super.key, required this.path});

  final String path;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final children = ref.watch(folderChildrenProvider(path));
    final songs = ref.watch(folderSongsProvider(path));
    final rules = ref.watch(folderRulesProvider).valueOrNull ?? const {};
    final blacklisted = rules[path] ?? false;
    final actions = ref.read(libraryActionsProvider);
    final player = ref.read(playerControllerProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: Text(folderName(path), maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: blacklisted ? 'Include folder' : 'Exclude from library',
            onPressed: () => actions.setFolderBlacklisted(path, !blacklisted),
            icon: Icon(
              blacklisted
                  ? Icons.visibility_off_rounded
                  : Icons.visibility_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Rescan this folder',
            onPressed: () =>
                ref.read(scanControllerProvider.notifier).run([path]),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: _Breadcrumbs(
              path: path,
              onTap: (target) => context.push(
                '/folder?path=${Uri.encodeQueryComponent(target)}',
              ),
            ),
          ),
          if (blacklisted)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Card(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: ListTile(
                    leading: Icon(
                      Icons.visibility_off_rounded,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                    title: Text(
                      'This folder is excluded',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                    subtitle: Text(
                      'It is skipped during scans until you include it again.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          children.maybeWhen(
            data: (folders) => SliverList.builder(
              itemCount: folders.length,
              itemBuilder: (context, index) =>
                  _FolderRow(folder: folders[index]),
            ),
            orElse: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
          ),
          songs.when(
            loading: () => const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            ),
            error: (error, _) => SliverToBoxAdapter(
              child: EmptyState(
                icon: Icons.error_outline_rounded,
                title: 'Could not read this folder',
                message: '$error',
              ),
            ),
            data: (list) => list.isEmpty
                ? const SliverToBoxAdapter(
                    child: EmptyState(
                      compact: true,
                      icon: Icons.music_note_outlined,
                      title: 'No playable files here',
                      message: 'Subfolders are listed above.',
                    ),
                  )
                : SliverList.builder(
                    itemCount: list.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 16, 4),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${list.length} songs',
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Play all',
                                onPressed: () => player.playQueue(
                                  list,
                                  source: PlaybackSource(folderName(path)),
                                ),
                                icon: const Icon(Icons.play_arrow_rounded),
                              ),
                              IconButton(
                                tooltip: 'Shuffle',
                                onPressed: () => player.playQueue(
                                  List.of(list)..shuffle(),
                                  source: PlaybackSource(folderName(path)),
                                  shuffle: ShuffleMode.songs,
                                ),
                                icon: const Icon(Icons.shuffle_rounded),
                              ),
                            ],
                          ),
                        );
                      }
                      final song = list[index - 1];
                      return SongTile(
                        song: song,
                        showAlbum: false,
                        onTap: () => player.playSong(song, context: list),
                      );
                    },
                  ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }
}

class _Breadcrumbs extends StatelessWidget {
  const _Breadcrumbs({required this.path, required this.onTap});

  final String path;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final segments = path.split('/').where((s) => s.isNotEmpty).toList();
    final scheme = Theme.of(context).colorScheme;
    final crumbs = <Widget>[];
    var current = '';
    for (final segment in segments) {
      current = '$current/$segment';
      final target = current;
      crumbs.add(
        InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onTap(target),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(segment, style: Theme.of(context).textTheme.labelMedium),
          ),
        ),
      );
      crumbs.add(
        Icon(Icons.chevron_right_rounded, size: 16, color: scheme.onSurfaceVariant),
      );
    }
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: crumbs,
      ),
    );
  }
}
