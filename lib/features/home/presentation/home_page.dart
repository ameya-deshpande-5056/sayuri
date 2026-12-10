import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/settings/shortcut_categories.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../../player/data/queue.dart';
import '../data/recommendations.dart';

/// Every play event, used to build the recommendation feed.
final homeEventsProvider = FutureProvider<List<ListeningEvent>>((ref) async {
  ref.watch(libraryRevisionProvider);
  ref.watch(playHistoryRevisionProvider);
  return ref.watch(databaseProvider).eventsSince(
        DateTime.fromMillisecondsSinceEpoch(0),
      );
});

final homeRowsProvider = FutureProvider<List<HomeRow>>((ref) async {
  final songs = await ref.watch(allSongsProvider.future);
  final events = await ref.watch(homeEventsProvider.future);
  final settings = ref.watch(settingsProvider);
  final engine = RecommendationEngine(
    songs: songs,
    events: events,
    now: DateTime.now(),
  );
  return engine.buildRows(settings.homeRows);
});

final homeEngineProvider = FutureProvider<RecommendationEngine>((ref) async {
  final songs = await ref.watch(allSongsProvider.future);
  final events = await ref.watch(homeEventsProvider.future);
  return RecommendationEngine(songs: songs, events: events, now: DateTime.now());
});

/// The home feed: shortcuts, daily mixes and configurable recommendation rows.
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(homeRowsProvider);
    final songs = ref.watch(allSongsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(homeEventsProvider);
        await ref.read(scanControllerProvider.notifier).scanAll();
      },
      child: ScrollAware(
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: _Greeting()),
            if (songs.valueOrNull?.isEmpty ?? false)
              SliverFillRemaining(
                hasScrollBody: false,
                child: EmptyState(
                  icon: Icons.library_music_outlined,
                  title: 'Your library is empty',
                  message:
                      'Point Sayuri at a folder of music and it will read tags, '
                      'covers and play counts on this device.',
                  action: FilledButton.icon(
                    onPressed: () =>
                        ref.read(scanControllerProvider.notifier).scanAll(),
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('Scan for music'),
                  ),
                ),
              )
            else ...[
              const SliverToBoxAdapter(child: _OtoQuickActionsRow()),
              ...rows.when(
                data: (list) => [
                  for (final row in list)
                    SliverToBoxAdapter(child: _HomeRowSection(row: row)),
                ],
                loading: () => [
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  ),
                ],
                error: (error, _) => [
                  SliverToBoxAdapter(
                    child: EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Could not build your feed',
                      message: '$error',
                    ),
                  ),
                ],
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ],
        ),
      ),
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting();

  @override
  Widget build(BuildContext context) {
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            greeting,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: -1.2,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            'Fresh from your own library',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

/// One titled row of home shortcuts per category (G14).
///
/// Public, like [HomeArtistSection], so a widget test can render fixed
/// categories and see the shortcut a tap produces; the home feed supplies the
/// persisted categories and routes the choice through the single player.
class HomeShortcutSection extends StatelessWidget {
  const HomeShortcutSection({
    super.key,
    required this.categories,
    required this.onSelected,
  });

  final List<ShortcutCategory> categories;
  final ValueChanged<HomeShortcut> onSelected;

  @override
  Widget build(BuildContext context) {
    final visible = categories
        .where((category) => category.shortcuts.isNotEmpty)
        .toList();
    if (visible.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final category in visible) ...[
          SectionHeader(
            title: category.name,
            subtitle: category.shortcuts.length == 1
                ? '1 shortcut'
                : '${category.shortcuts.length} shortcuts',
          ),
          SizedBox(
            height: 112,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              children: [
                for (final shortcut in category.shortcuts)
                  _Shortcut(
                    icon: _ShortcutActions.icon(shortcut),
                    label: shortcut.label,
                    onTap: () => onSelected(shortcut),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// Four tinted quick-action circles matching Oto Music+'s Home top bar.
class _OtoQuickActionsRow extends ConsumerWidget {
  const _OtoQuickActionsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final player = ref.read(playerControllerProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Expanded(
            child: _QuickCircle(
              icon: Icons.history_rounded,
              label: 'History',
              bgColor:
                  isDark ? const Color(0xFF28203D) : const Color(0xFFEDE7F6),
              iconColor:
                  isDark ? const Color(0xFFB39DDB) : const Color(0xFF5E35B1),
              onTap: () =>
                  context.push('/playlist?smart=${SmartPlaylist.recentlyPlayed.name}'),
            ),
          ),
          Expanded(
            child: _QuickCircle(
              icon: Icons.favorite_rounded,
              label: 'Favorites',
              bgColor:
                  isDark ? const Color(0xFF3D1E26) : const Color(0xFFFCE4EC),
              iconColor:
                  isDark ? const Color(0xFFF48FB1) : const Color(0xFFC2185B),
              onTap: () =>
                  context.push('/playlist?smart=${SmartPlaylist.favorites.name}'),
            ),
          ),
          Expanded(
            child: _QuickCircle(
              icon: Icons.trending_up_rounded,
              label: 'Most played',
              bgColor:
                  isDark ? const Color(0xFF1B3320) : const Color(0xFFE8F5E9),
              iconColor:
                  isDark ? const Color(0xFF66BB6A) : const Color(0xFF2E7D32),
              onTap: () =>
                  context.push('/playlist?smart=${SmartPlaylist.mostPlayed.name}'),
            ),
          ),
          Expanded(
            child: _QuickCircle(
              icon: Icons.shuffle_rounded,
              label: 'Shuffle',
              bgColor:
                  isDark ? const Color(0xFF2C1E3D) : const Color(0xFFF3E5F5),
              iconColor:
                  isDark ? const Color(0xFFBA68C8) : const Color(0xFF7B1FA2),
              onTap: () async {
                final songs = List<Song>.of(
                  await ref.read(allSongsProvider.future),
                )..shuffle();
                if (songs.isEmpty) return;
                await player.playQueue(
                  songs,
                  source: PlaybackSource.shuffle,
                  shuffle: ShuffleMode.songs,
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickCircle extends StatelessWidget {
  const _QuickCircle({
    required this.icon,
    required this.label,
    required this.bgColor,
    required this.iconColor,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color bgColor;
  final Color iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: bgColor,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: iconColor, size: 24),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Runs a home shortcut through the single playback path.
class _ShortcutActions {
  _ShortcutActions(this._ref);

  final WidgetRef _ref;

  static IconData icon(HomeShortcut shortcut) => switch (shortcut) {
        HomeShortcut.shuffle => Icons.shuffle_rounded,
        HomeShortcut.favorites => Icons.favorite_rounded,
        HomeShortcut.mostPlayed => Icons.trending_up_rounded,
        HomeShortcut.recentlyPlayed => Icons.history_rounded,
        HomeShortcut.forgotten => Icons.hourglass_empty_rounded,
        HomeShortcut.stats => Icons.insights_rounded,
      };

  Future<void> run(HomeShortcut shortcut, BuildContext context) async {
    if (shortcut == HomeShortcut.stats) {
      context.push('/stats');
      return;
    }
    final player = _ref.read(playerControllerProvider.notifier);
    switch (shortcut) {
      case HomeShortcut.shuffle:
        final songs = List<Song>.of(await _ref.read(allSongsProvider.future))
          ..shuffle();
        if (songs.isEmpty) return;
        await player.playQueue(
          songs,
          source: PlaybackSource.shuffle,
          shuffle: ShuffleMode.songs,
        );
      case HomeShortcut.favorites:
        final songs = List<Song>.of(await _ref.read(favoritesProvider.future))
          ..shuffle();
        if (songs.isEmpty) return;
        await player.playQueue(
          songs,
          source: PlaybackSource.favorites,
          shuffle: ShuffleMode.songs,
        );
      case HomeShortcut.mostPlayed:
        final songs = List<Song>.of(await _ref.read(allSongsProvider.future))
          ..sort((a, b) => b.playCount.compareTo(a.playCount));
        final meaningful = songs.where((song) => song.playCount > 0).toList();
        if (meaningful.isEmpty) return;
        await player.playQueue(
          meaningful,
          source: const PlaybackSource('Most played'),
        );
      case HomeShortcut.recentlyPlayed:
        final songs = (await _ref.read(allSongsProvider.future))
            .where((song) => song.lastPlayed != null)
            .toList()
          ..sort((a, b) => b.lastPlayed!.compareTo(a.lastPlayed!));
        if (songs.isEmpty) return;
        await player.playQueue(
          songs,
          source: const PlaybackSource('Recently played'),
        );
      case HomeShortcut.forgotten:
        final cutoff = DateTime.now().subtract(const Duration(days: 60));
        final songs = (await _ref.read(allSongsProvider.future))
            .where(
              (song) =>
                  song.lastPlayed == null || song.lastPlayed!.isBefore(cutoff),
            )
            .toList()
          ..shuffle();
        if (songs.isEmpty) return;
        await player.playQueue(
          songs,
          source: const PlaybackSource('Forgotten favourites'),
          shuffle: ShuffleMode.songs,
        );
      case HomeShortcut.stats:
        context.push('/stats');
    }
  }
}

class _Shortcut extends StatelessWidget {
  const _Shortcut({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 80,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: scheme.onSecondaryContainer,
                size: 28,
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HomeRowSection extends ConsumerWidget {
  const _HomeRowSection({required this.row});

  final HomeRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final settings = ref.watch(settingsProvider);
    if (row.kind == HomeRowKind.shortcuts) {
      return HomeShortcutSection(
        categories: settings.shortcutCategories,
        onSelected: (shortcut) => _ShortcutActions(ref).run(shortcut, context),
      );
    }
    if (row.kind == HomeRowKind.pinned) {
      return ref.watch(pinnedItemsProvider).maybeWhen(
            data: (items) =>
                items.isEmpty ? const SizedBox.shrink() : _PinnedRow(items: items),
            orElse: () => const SizedBox.shrink(),
          );
    }
    if (row.kind == HomeRowKind.listeningStats) {
      return const _StatsCard();
    }
    if (row.kind == HomeRowKind.smartPlaylists) {
      return const _SmartPlaylistsRow();
    }
    if (row.kind == HomeRowKind.dailyMixes) {
      return _DailyMixes(mixes: row.mixes);
    }
    if (row.kind == HomeRowKind.folders) {
      return const _FoldersRow();
    }
    if (row.artists.isNotEmpty) {
      return HomeArtistSection(
        title: row.kind.label,
        artists: row.artists,
        onTapArtist: (artist) => context.push(
          '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () async {
              await ref.read(playerControllerProvider.notifier).playQueue(
                    List<Song>.of(row.songs)..shuffle(),
                    source: PlaybackSource(row.kind.label),
                    shuffle: ShuffleMode.songs,
                  );
            },
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row.kind.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  if (settings.showSeeAllButton) ...[
                    const SizedBox(width: 10),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 20,
                      color: scheme.primary,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 21),
          if (row.kind == HomeRowKind.recentSongs)
            SizedBox(
              height: 72,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: row.songs.length,
                itemBuilder: (context, index) => _RecentSongPill(
                  song: row.songs[index],
                  context_: row.songs,
                ),
              ),
            )
          else
            SizedBox(
              height: 170,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: row.songs.length,
                itemBuilder: (context, index) {
                  final song = row.songs[index];
                  return _SongCard(song: song, context_: row.songs);
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentSongPill extends ConsumerWidget {
  const _RecentSongPill({required this.song, required this.context_});

  final Song song;
  final List<Song> context_;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 150, maxWidth: 220),
        child: Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => ref
                .read(playerControllerProvider.notifier)
                .playSong(song, context: context_),
            child: SizedBox(
              height: 72,
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(8),
                      child: AlbumArtwork(
                        path: song.artworkPath,
                        label: song.displayAlbum,
                        size: 48,
                        borderRadius: 12,
                      ),
                    ),
                    const SizedBox(width: 2),
                    Flexible(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            song.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            song.displayArtist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SongCard extends ConsumerWidget {
  const _SongCard({required this.song, required this.context_});

  final Song song;
  final List<Song> context_;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: SizedBox(
        width: 124,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => ref
              .read(playerControllerProvider.notifier)
              .playSong(song, context: context_),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(10),
                clipBehavior: Clip.antiAlias,
                child: AlbumArtwork(
                  path: song.artworkPath,
                  label: song.displayAlbum,
                  size: 124,
                  borderRadius: 10,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                song.title,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Text(
                song.displayArtist,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DailyMixes extends ConsumerWidget {
  const _DailyMixes({required this.mixes});

  final List<SmartMix> mixes;

  static const _lightPalettes = <(Color bg, Color fg)>[
    (Color(0xFFD3E3FD), Color(0xFF041E49)), // Cobalt
    (Color(0xFFC4EED0), Color(0xFF072711)), // Mint
    (Color(0xFFFFD8E4), Color(0xFF31111D)), // Rose
    (Color(0xFFFFE0B2), Color(0xFF331B00)), // Amber
    (Color(0xFFE8DEF8), Color(0xFF21005D)), // Violet
    (Color(0xFFB2EBF2), Color(0xFF002022)), // Teal
    (Color(0xFFF9DEDC), Color(0xFF410E0B)), // Coral
  ];

  static const _darkPalettes = <(Color bg, Color fg)>[
    (Color(0xFF1F3A60), Color(0xFFD3E3FD)), // Cobalt
    (Color(0xFF1B4332), Color(0xFFC4EED0)), // Mint
    (Color(0xFF5C263B), Color(0xFFFFD8E4)), // Rose
    (Color(0xFF533513), Color(0xFFFFE0B2)), // Amber
    (Color(0xFF3E2D5F), Color(0xFFE8DEF8)), // Violet
    (Color(0xFF16434A), Color(0xFFB2EBF2)), // Teal
    (Color(0xFF5C2320), Color(0xFFF9DEDC)), // Coral
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (mixes.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palettes = isDark ? _darkPalettes : _lightPalettes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Daily mixes',
          subtitle: 'Built from what you actually play',
        ),
        SizedBox(
          height: 178,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: mixes.length,
            itemBuilder: (context, index) {
              final mix = mixes[index];
              final (cardBg, cardFg) = palettes[index % palettes.length];
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: 240,
                  child: Material(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(22),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        await ref
                            .read(playerControllerProvider.notifier)
                            .playQueue(
                              mix.songs,
                              source: PlaybackSource(mix.title, icon: 'mix'),
                              shuffle: ShuffleMode.songs,
                            );
                      },
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.auto_awesome_rounded, color: cardFg),
                                const Spacer(),
                                Icon(Icons.play_circle_fill_rounded,
                                    color: cardFg),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              mix.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: cardFg,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${mix.songs.length} tracks',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(
                                    color: cardFg.withValues(alpha: 0.8),
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _StatsCard extends ConsumerWidget {
  const _StatsCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(homeEventsProvider);
    final songs = ref.watch(allSongsProvider).valueOrNull ?? const <Song>[];
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      child: Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/stats'),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'YOUR LIBRARY',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.98,
                    fontWeight: FontWeight.w500,
                    color: scheme.primary,
                  ),
                ),
                Text(
                  'Listening stats',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 16),
                events.when(
                  data: (list) {
                    final total = list.fold(
                      Duration.zero,
                      (sum, event) => sum + event.listened,
                    );
                    final uniqueSongIds = list.map((e) => e.songId).toSet();
                    final playCounts = <int, int>{};
                    for (final e in list) {
                      playCounts[e.songId] = (playCounts[e.songId] ?? 0) + 1;
                    }
                    int? topSongId;
                    var topCount = 0;
                    playCounts.forEach((id, count) {
                      if (count > topCount) {
                        topCount = count;
                        topSongId = id;
                      }
                    });
                    final topSongTitle = topSongId == null
                        ? '-'
                        : songs
                                .where((s) => s.id == topSongId)
                                .map((s) => s.title)
                                .firstOrNull ??
                            '-';

                    return Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _StatMetric(
                                value: CountUpText(
                                  value: list.length,
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                label: 'PLAYS',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _StatMetric(
                                value: CountUpText(
                                  value: total.inMinutes,
                                  suffix: ' min',
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                label: 'LISTENED',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(
                              child: _StatMetric(
                                value: CountUpText(
                                  value: uniqueSongIds.length,
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                label: 'EXPLORED',
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _StatMetric(
                                value: Text(
                                  topSongTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w600,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                label: 'TOP TRACK',
                              ),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                  loading: () => const LinearProgressIndicator(),
                  error: (error, _) => Text('$error'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatMetric extends StatelessWidget {
  const _StatMetric({required this.value, required this.label});

  final Widget value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        value,
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            letterSpacing: 1.65,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SmartPlaylistsRow extends ConsumerWidget {
  const _SmartPlaylistsRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    const playlists = [
      SmartPlaylist.favorites,
      SmartPlaylist.recentlyAdded,
      SmartPlaylist.mostPlayed,
      SmartPlaylist.onRepeat,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Smart playlists'),
        SizedBox(
          height: 204,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: playlists.length,
            separatorBuilder: (_, __) => const SizedBox(width: 16),
            itemBuilder: (context, index) {
              final playlist = playlists[index];
              final songs = ref.watch(smartPlaylistSongsProvider(playlist));
              final scheme = Theme.of(context).colorScheme;
              final base = HSLColor.fromColor(scheme.primaryContainer)
                  .withHue((index * 64.0 + 20) % 360)
                  .toColor();
              return Material(
                color: base,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () async {
                    final list = await ref.read(
                      smartPlaylistSongsProvider(playlist).future,
                    );
                    if (list.isEmpty) return;
                    await ref.read(playerControllerProvider.notifier).playQueue(
                          List<Song>.of(list)..shuffle(),
                          source: PlaybackSource(playlist.label),
                          shuffle: ShuffleMode.songs,
                        );
                  },
                  child: SizedBox(
                    width: 150,
                    height: 200,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: scheme.onPrimaryContainer.withValues(alpha: 0.12),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.auto_awesome_motion_rounded,
                              size: 20,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                playlist.label,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: scheme.onPrimaryContainer,
                                    ),
                              ),
                              if (songs.valueOrNull != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  '${songs.valueOrNull!.length} songs',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onPrimaryContainer
                                        .withValues(alpha: 0.78),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _PinnedRow extends ConsumerWidget {
  const _PinnedRow({required this.items});

  final List<PinnedItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Pinned'),
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = items[index];
              return ActionChip(
                avatar: Icon(
                  item.type == 'album'
                      ? Icons.album_rounded
                      : item.type == 'artist'
                          ? Icons.person_rounded
                          : Icons.queue_music_rounded,
                  size: 18,
                ),
                label: Text(item.itemId),
                onPressed: () {
                  switch (item.type) {
                    case 'artist':
                      context.push('/artist?name=${Uri.encodeQueryComponent(item.itemId)}');
                    default:
                      context.push(
                        '/album?name=${Uri.encodeQueryComponent(item.itemId)}'
                        '&artist=${Uri.encodeQueryComponent(item.itemId)}',
                      );
                  }
                },
              );
            },
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// A horizontal row of circular artist cards for the artist home rows (G21).
///
/// Shared by every artist row kind (Artists, Top artists, On repeat artists,
/// Trending artists, Forgotten artists), so each one renders real artists and
/// opens the artist page on the same platforms as the rest of the app.
class HomeArtistSection extends StatelessWidget {
  const HomeArtistSection({
    super.key,
    required this.title,
    required this.artists,
    required this.onTapArtist,
  });

  final String title;
  final List<HomeArtist> artists;
  final ValueChanged<HomeArtist> onTapArtist;

  @override
  Widget build(BuildContext context) {
    if (artists.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: title,
          subtitle: artists.length == 1
              ? '1 artist'
              : '${artists.length} artists',
        ),
        SizedBox(
          height: 176,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: artists.length,
            itemBuilder: (context, index) {
              final artist = artists[index];
              return Padding(
                padding: const EdgeInsets.only(right: 12),
                child: SizedBox(
                  width: 124,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onTapArtist(artist),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AlbumArtwork(
                          path: artist.artworkPath,
                          label: artist.name,
                          size: 124,
                          borderRadius: 62,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          artist.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        Text(
                          artist.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: scheme.onSurfaceVariant,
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
      ],
    );
  }
}

/// The premium "folders on home" row: the folders with the most songs.
class _FoldersRow extends ConsumerWidget {
  const _FoldersRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final folders = ref.watch(folderTreeProvider).valueOrNull ??
        const <LibraryFolder>[];
    final populated = folders
        .where((folder) => folder.songCount > 0)
        .toList()
      ..sort((a, b) => b.songCount.compareTo(a.songCount));
    if (populated.isEmpty) return const SizedBox.shrink();
    final shown = populated.take(12).toList();
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(
          title: 'Folders',
          action: TextButton(
            onPressed: () => context.push('/folders'),
            child: const Text('Browse all'),
          ),
        ),
        SizedBox(
          height: 120,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final folder = shown[index];
              return SizedBox(
                width: 168,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push(
                      '/folder?path=${Uri.encodeQueryComponent(folder.path)}',
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.folder_rounded,
                            color: scheme.primary,
                            size: 26,
                          ),
                          const Spacer(),
                          Text(
                            folder.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          Text(
                            '${folder.songCount} songs',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
