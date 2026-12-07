import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../data/listening_stats.dart';

final statsRangeProvider = StateProvider<StatsRange>((ref) => StatsRange.month);

final statsEventsProvider = FutureProvider<List<ListeningEvent>>((ref) async {
  ref.watch(libraryRevisionProvider);
  ref.watch(playHistoryRevisionProvider);
  final range = ref.watch(statsRangeProvider);
  final since =
      DateTime.now().subtract(range.sinceDuration(DateTime.now()));
  return ref.watch(databaseProvider).eventsSince(since);
});

final listeningStatsProvider = FutureProvider<ListeningStats>((ref) async {
  final songs = await ref.watch(allSongsProvider.future);
  final events = await ref.watch(statsEventsProvider.future);
  return ListeningStats.compute(
    events,
    songs,
    range: ref.watch(statsRangeProvider),
  );
});

/// Listening statistics with a range selector, heatmap and stat rings.
class StatsPage extends ConsumerWidget {
  const StatsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final range = ref.watch(statsRangeProvider);
    final stats = ref.watch(listeningStatsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Listening stats'),
        actions: [
          IconButton(
            tooltip: 'Backup',
            onPressed: () => context.push('/backup'),
            icon: const Icon(Icons.backup_rounded),
          ),
        ],
      ),
      body: stats.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not build stats',
          message: '$error',
        ),
        data: (data) {
          if (data.totalPlays == 0) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: SegmentedPills<StatsRange>(
                    values: StatsRange.values,
                    selected: range,
                    labelBuilder: (value) => value.label,
                    onSelected: (value) =>
                        ref.read(statsRangeProvider.notifier).state = value,
                  ),
                ),
                const Expanded(
                  child: EmptyState(
                    icon: Icons.insights_rounded,
                    title: 'Nothing to measure yet',
                    message:
                        'Play a few songs and Sayuri will chart your listening '
                        'right here, entirely on this device.',
                  ),
                ),
              ],
            );
          }
          final events = ref.watch(statsEventsProvider).valueOrNull ?? const [];
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 150),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 14),
                child: Text(
                  'Listening stats',
                  style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                        fontSize: 36,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -1.2,
                      ),
                ),
              ),
              _OtoSegmentedControl<StatsRange>(
                values: StatsRange.values,
                selected: range,
                labelBuilder: (value) => value.label,
                onSelected: (value) =>
                    ref.read(statsRangeProvider.notifier).state = value,
              ),
              const SizedBox(height: 18),
              // Hero card (24dp radius, 16dp padding, 60sp hero count)
              _StatCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TIME LISTENED',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.2,
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      formatTotalDuration(data.totalListened),
                      style: TextStyle(
                        fontSize: 60,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -2.4,
                        height: 1.0,
                        color: scheme.onSurface,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '${data.totalPlays} plays · Avg ${formatTotalDuration(data.averagePerDay)} / day',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // 2-col row: Streak + Top Artist (18dp gap, minHeight 150)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: _StatCard(
                        minHeight: 150,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'LONGEST STREAK',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2,
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                            Text(
                              '${data.streak}d',
                              style: TextStyle(
                                fontSize: 34,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -1.0,
                                color: scheme.onSurface,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            Text(
                              data.busiestDay != null
                                  ? 'Peak: ${data.busiestDay!.minutes}m'
                                  : 'Keep listening',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: _StatCard(
                        minHeight: 150,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'TOP ARTIST',
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 1.2,
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                            if (data.topArtists.isNotEmpty) ...[
                              AlbumArtwork(
                                path: data.topArtists.first.artworkPath,
                                label: data.topArtists.first.label,
                                size: 48,
                                borderRadius: 24,
                                icon: Icons.person_rounded,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                data.topArtists.first.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                '${data.topArtists.first.value} plays',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ] else
                              Text(
                                '—',
                                style: TextStyle(
                                  fontSize: 34,
                                  fontWeight: FontWeight.w800,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              // 7x6 When-you-listen Heatmap card
              _StatCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'When you listen',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 18),
                    _SevenBySixHeatmap(events: events),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              _StatRings(stats: data),
              const SizedBox(height: 18),
              const SectionHeader(title: 'Top songs'),
              for (final entry in data.topSongs)
                ListTile(
                  leading: AlbumArtwork(
                    path: entry.artworkPath,
                    label: entry.label,
                    size: 46,
                    borderRadius: 12,
                  ),
                  title: Text(entry.label, maxLines: 1),
                  subtitle: Text(entry.subtitle ?? '', maxLines: 1),
                  trailing: Text(
                    '${entry.value} plays',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              const SectionHeader(title: 'Top albums'),
              for (final entry in data.topAlbums)
                ListTile(
                  leading: AlbumArtwork(
                    path: entry.artworkPath,
                    label: entry.label,
                    size: 46,
                    borderRadius: 12,
                    icon: Icons.album_rounded,
                  ),
                  title: Text(entry.label, maxLines: 1),
                  trailing: Text('${entry.value} plays'),
                ),
              const SectionHeader(title: 'Top artists'),
              for (final entry in data.topArtists)
                ListTile(
                  leading: AlbumArtwork(
                    path: entry.artworkPath,
                    label: entry.label,
                    size: 46,
                    borderRadius: 23,
                    icon: Icons.person_rounded,
                  ),
                  title: Text(entry.label, maxLines: 1),
                  trailing: Text('${entry.value} plays'),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.child, this.minHeight});

  final Widget child;
  final double? minHeight;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: minHeight != null ? BoxConstraints(minHeight: minHeight!) : null,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
      ),
      child: child,
    );
  }
}

class _OtoSegmentedControl<T> extends StatelessWidget {
  const _OtoSegmentedControl({
    required this.values,
    required this.selected,
    required this.labelBuilder,
    required this.onSelected,
  });

  final List<T> values;
  final T selected;
  final String Function(T) labelBuilder;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedIndex = values.indexOf(selected).clamp(0, values.length - 1);
    return Container(
      height: 40,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final segWidth = constraints.maxWidth / values.length;
          return Stack(
            children: [
              AnimatedPositioned(
                duration: const Duration(milliseconds: 280),
                curve: const Cubic(0.3, 0.7, 0.4, 1.0),
                left: selectedIndex * segWidth,
                top: 0,
                bottom: 0,
                width: segWidth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
              Row(
                children: [
                  for (final value in values)
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => onSelected(value),
                        child: Center(
                          child: Text(
                            labelBuilder(value),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: value == selected
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              color: value == selected
                                  ? scheme.onPrimary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SevenBySixHeatmap extends StatelessWidget {
  const _SevenBySixHeatmap({required this.events});

  final List<ListeningEvent> events;

  static const _days = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
  static const _hours = ['Night', 'Early', 'Morn', 'Midday', 'Eve', 'Late'];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final grid = List.generate(7, (_) => List<int>.filled(6, 0));
    var maxBucket = 1;
    for (final e in events) {
      final d = e.playedAt.weekday - 1;
      final h = (e.playedAt.hour ~/ 4).clamp(0, 5);
      final next = ++grid[d][h];
      if (next > maxBucket) maxBucket = next;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 22, bottom: 6),
            child: Row(
              children: [
                for (var c = 0; c < 6; c++)
                  Container(
                    width: 34,
                    margin: EdgeInsets.only(right: c < 5 ? 7 : 0),
                    alignment: Alignment.center,
                    child: Text(
                      _hours[c],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var r = 0; r < 7; r++)
            Padding(
              padding: EdgeInsets.only(bottom: r < 6 ? 7 : 0),
              child: Row(
                children: [
                  SizedBox(
                    width: 16,
                    child: Text(
                      _days[r],
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  for (var c = 0; c < 6; c++)
                    Tooltip(
                      message: '${_days[r]} · ${_hours[c]}: ${grid[r][c]} plays',
                      child: Container(
                        width: 34,
                        height: 34,
                        margin: EdgeInsets.only(right: c < 5 ? 7 : 0),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          color: _bucketColor(scheme, grid[r][c], maxBucket),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static Color _bucketColor(ColorScheme scheme, int count, int maxCount) {
    if (count <= 0) return scheme.surfaceContainerHighest;
    final ratio = count / maxCount;
    if (ratio <= 0.25) return scheme.primary.withValues(alpha: 0.24);
    if (ratio <= 0.5) return scheme.primary.withValues(alpha: 0.48);
    if (ratio <= 0.75) return scheme.primary.withValues(alpha: 0.74);
    return scheme.primary;
  }
}

class _StatRings extends StatelessWidget {
  const _StatRings({required this.stats});

  final ListeningStats stats;

  @override
  Widget build(BuildContext context) {
    final rings = stats.ringFractions;
    if (rings.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return _StatCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'This week',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 14,
            runSpacing: 14,
            alignment: WrapAlignment.spaceEvenly,
            children: [
              for (final ring in rings)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 56,
                      height: 56,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          CircularProgressIndicator(
                            value: ring.$2.clamp(0.0, 1.0),
                            strokeWidth: 6,
                            strokeCap: StrokeCap.round,
                            backgroundColor: scheme.surfaceContainerHighest,
                          ),
                          if (stats.busiestDay != null)
                            Text(
                              '${(ring.$2 * stats.busiestDay!.minutes).round()}',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 56,
                      child: Text(
                        _weekdayName(ring.$1),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 10.5),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  static String _weekdayName(String value) {
    final index = int.tryParse(value);
    if (index == null) return value;
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][
        math.max(0, math.min(6, index - 1))
    ];
  }
}
