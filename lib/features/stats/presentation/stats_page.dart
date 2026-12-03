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
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: InfoCard(
                        title: 'listened',
                        value: formatTotalDuration(data.totalListened),
                        icon: Icons.timer_outlined,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InfoCard(
                        title: 'plays',
                        value: '${data.totalPlays}',
                        icon: Icons.play_circle_outline_rounded,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: InfoCard(
                        title: 'day streak',
                        value: '${data.streak}',
                        icon: Icons.local_fire_department_outlined,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Activity',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const Spacer(),
                            if (data.busiestDay != null)
                              Text(
                                'Busiest: ${data.busiestDay!.minutes} min',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _Heatmap(days: data.heatmap),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Text(
                              'Average ${formatTotalDuration(data.averagePerDay)} a day',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            const Spacer(),
                            Text(
                              'Less',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            const SizedBox(width: 6),
                            for (var level = 0; level < 5; level++)
                              Container(
                                margin: const EdgeInsets.only(right: 3),
                                width: 12,
                                height: 12,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(3),
                                  color: _heatColor(scheme, level),
                                ),
                              ),
                            const SizedBox(width: 6),
                            Text(
                              'More',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: _StatRings(stats: data),
              ),
              const SectionHeader(title: 'Top songs'),
              for (final entry in data.topSongs)
                ListTile(
                  leading: AlbumArtwork(
                    path: entry.artworkPath,
                    label: entry.label,
                    size: 44,
                    borderRadius: 10,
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
                  leading: const Icon(Icons.album_rounded),
                  title: Text(entry.label, maxLines: 1),
                  trailing: Text('${entry.value} plays'),
                ),
              const SectionHeader(title: 'Top artists'),
              for (final entry in data.topArtists)
                ListTile(
                  leading: const Icon(Icons.person_rounded),
                  title: Text(entry.label, maxLines: 1),
                  trailing: Text('${entry.value} plays'),
                ),
            ],
          );
        },
      ),
    );
  }

  static Color _heatColor(ColorScheme scheme, int level) {
    return switch (level) {
      0 => scheme.surfaceContainerHighest,
      1 => scheme.primary.withValues(alpha: 0.2),
      2 => scheme.primary.withValues(alpha: 0.4),
      3 => scheme.primary.withValues(alpha: 0.7),
      _ => scheme.primary,
    };
  }
}

class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.days});

  final List<HeatmapDay> days;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (days.isEmpty) {
      return Text('No activity yet', style: Theme.of(context).textTheme.bodySmall);
    }
    final busiest = days.reduce(
      (a, b) => a.listened >= b.listened ? a : b,
    ).listened;
    final columns = ((days.length / 7).ceil()).clamp(1, 53);
    return SizedBox(
      height: 7 * 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var weekday = 0; weekday < 7; weekday++)
            Row(
              children: [
                for (var column = 0; column < columns; column++)
                  _cell(days, column * 7 + weekday, busiest, scheme),
              ],
            ),
        ],
      ),
    );
  }

  Widget _cell(
    List<HeatmapDay> days,
    int index,
    Duration busiest,
    ColorScheme scheme,
  ) {
    if (index >= days.length) {
      return const SizedBox(width: 14, height: 14);
    }
    final day = days[index];
    final level = ListeningStats.heatLevel(day.listened, busiest);
    return Padding(
      padding: const EdgeInsets.only(right: 2, bottom: 2),
      child: Tooltip(
        message: '${formatRelativeDate(day.date)} · ${day.minutes} min',
        child: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(3),
            color: switch (level) {
              0 => scheme.surfaceContainerHighest,
              1 => scheme.primary.withValues(alpha: 0.25),
              2 => scheme.primary.withValues(alpha: 0.45),
              3 => scheme.primary.withValues(alpha: 0.7),
              _ => scheme.primary,
            },
          ),
        ),
      ),
    );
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('This week', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 14),
            SizedBox(
              height: 140,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final ring in rings)
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 52,
                          height: 52,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              CircularProgressIndicator(
                                value: ring.$2.clamp(0.0, 1.0),
                                strokeWidth: 5,
                                backgroundColor: scheme.surfaceContainerHighest,
                              ),
                              if (stats.busiestDay != null)
                                Text(
                                  '${(ring.$2 * stats.busiestDay!.minutes).round()}',
                                  style: Theme.of(context).textTheme.labelSmall,
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _weekdayName(ring.$1),
                          style: Theme.of(context).textTheme.labelSmall,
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

  static String _weekdayName(String value) {
    final index = int.tryParse(value);
    if (index == null) return value;
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][
        math.max(0, math.min(6, index - 1))
    ];
  }
}
