import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../backup/data/scheduled_backup.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../presentation/home_page.dart';
import 'recommendations.dart';

const lastRecommendationMaintenanceKey = 'sayuri.recommendations.last';
const recommendationSnapshotKey = 'sayuri.recommendations.snapshot';

/// A listening mode discovered from the user's play history (G22).
class ListeningMode {
  const ListeningMode({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.songIds,
    required this.playCount,
  });

  final String id;
  final String title;
  final String subtitle;
  final List<int> songIds;
  final int playCount;

  Map<String, Object?> toJson() => {
        'id': id,
        'title': title,
        'subtitle': subtitle,
        'songIds': songIds,
        'playCount': playCount,
      };

  static ListeningMode? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'] as String?;
    final title = raw['title'] as String?;
    final subtitle = raw['subtitle'] as String? ?? '';
    final playCount = (raw['playCount'] as num?)?.toInt() ?? 0;
    final songIds = (raw['songIds'] as List?)
            ?.whereType<num>()
            .map((e) => e.toInt())
            .toList() ??
        const <int>[];
    if (id == null || title == null || songIds.isEmpty) return null;
    return ListeningMode(
      id: id,
      title: title,
      subtitle: subtitle,
      songIds: songIds,
      playCount: playCount,
    );
  }
}

/// Cached output of the periodic recommendation maintenance job (G22).
class RecommendationSnapshot {
  const RecommendationSnapshot({
    required this.generatedAt,
    required this.prunedEvents,
    required this.modes,
    required this.topArtistAffinity,
  });

  final DateTime generatedAt;
  final int prunedEvents;
  final List<ListeningMode> modes;
  final Map<String, double> topArtistAffinity;

  Map<String, Object?> toJson() => {
        'generatedAt': generatedAt.millisecondsSinceEpoch,
        'prunedEvents': prunedEvents,
        'modes': [for (final m in modes) m.toJson()],
        'topArtistAffinity': topArtistAffinity,
      };

  static RecommendationSnapshot? fromJsonString(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final ts = (decoded['generatedAt'] as num?)?.toInt();
      if (ts == null) return null;
      final pruned = (decoded['prunedEvents'] as num?)?.toInt() ?? 0;
      final modes = (decoded['modes'] as List?)
              ?.map(ListeningMode.fromJson)
              .whereType<ListeningMode>()
              .toList() ??
          const <ListeningMode>[];
      final affinityRaw = decoded['topArtistAffinity'];
      final affinity = <String, double>{};
      if (affinityRaw is Map) {
        for (final entry in affinityRaw.entries) {
          if (entry.key is String && entry.value is num) {
            affinity[entry.key as String] = (entry.value as num).toDouble();
          }
        }
      }
      return RecommendationSnapshot(
        generatedAt: DateTime.fromMillisecondsSinceEpoch(ts),
        prunedEvents: pruned,
        modes: modes,
        topArtistAffinity: affinity,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Discovers time-of-day listening modes from [events] and [songs].
List<ListeningMode> discoverListeningModes(
  List<Song> songs,
  List<ListeningEvent> events, {
  int minPlaysPerMode = 2,
}) {
  final byId = {for (final song in songs) song.id: song};
  final buckets = <String, Map<int, int>>{
    'morning': {},
    'afternoon': {},
    'evening': {},
    'late_night': {},
  };

  for (final event in events) {
    if (!byId.containsKey(event.songId)) continue;
    final hour = event.playedAt.hour;
    final bucket = switch (hour) {
      >= 5 && <= 11 => 'morning',
      >= 12 && <= 17 => 'afternoon',
      >= 18 && <= 22 => 'evening',
      _ => 'late_night',
    };
    buckets[bucket]![event.songId] = (buckets[bucket]![event.songId] ?? 0) + 1;
  }

  const labels = {
    'morning': ('Morning focus', '5:00 – 11:59'),
    'afternoon': ('Afternoon flow', '12:00 – 17:59'),
    'evening': ('Evening unwind', '18:00 – 22:59'),
    'late_night': ('Late night', '23:00 – 4:59'),
  };

  final modes = <ListeningMode>[];
  for (final entry in buckets.entries) {
    final totalPlays = entry.value.values.fold<int>(0, (a, b) => a + b);
    if (totalPlays < minPlaysPerMode) continue;
    final ranked = entry.value.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final songIds = ranked.take(20).map((e) => e.key).toList();
    final (title, subtitle) = labels[entry.key]!;
    modes.add(ListeningMode(
      id: entry.key,
      title: title,
      subtitle: subtitle,
      songIds: songIds,
      playCount: totalPlays,
    ));
  }
  modes.sort((a, b) => b.playCount.compareTo(a.playCount));
  return modes;
}

/// Runs retention cleanup and mode discovery if the 24-hour interval has
/// elapsed (or when [force] is true).
Future<RecommendationSnapshot?> runRecommendationMaintenance({
  SayuriDatabase? database,
  SharedPreferences? preferences,
  DateTime? now,
  Duration retention = const Duration(days: 180),
  Duration interval = const Duration(hours: 24),
  bool force = false,
}) async {
  final prefs = preferences ?? await SharedPreferences.getInstance();
  final currentNow = now ?? DateTime.now();
  final lastMs = prefs.getInt(lastRecommendationMaintenanceKey);
  if (!force && lastMs != null) {
    final last = DateTime.fromMillisecondsSinceEpoch(lastMs);
    if (currentNow.difference(last) < interval && !currentNow.isBefore(last)) {
      return RecommendationSnapshot.fromJsonString(
        prefs.getString(recommendationSnapshotKey),
      );
    }
  }

  final ownsDb = database == null;
  final db = database ?? await SayuriDatabase.openDefault();
  try {
    final pruned = await db.pruneListeningEvents(
      olderThan: currentNow.subtract(retention),
    );
    final songs = await db.songs();
    final events = await db.eventsSince(DateTime.fromMillisecondsSinceEpoch(0));
    final engine = RecommendationEngine(
      songs: songs,
      events: events,
      now: currentNow,
    );
    final affinityEntries = engine.artistAffinity.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final snapshot = RecommendationSnapshot(
      generatedAt: currentNow,
      prunedEvents: pruned,
      modes: discoverListeningModes(songs, events),
      topArtistAffinity: {
        for (final e in affinityEntries.take(20)) e.key: e.value,
      },
    );
    await prefs.setString(
      recommendationSnapshotKey,
      jsonEncode(snapshot.toJson()),
    );
    await prefs.setInt(
      lastRecommendationMaintenanceKey,
      currentNow.millisecondsSinceEpoch,
    );
    return snapshot;
  } finally {
    if (ownsDb) await db.close();
  }
}

/// Schedules periodic recommendation maintenance (retention + mode discovery).
class RecommendationScheduler {
  RecommendationScheduler({required this.database, this.workmanager});

  final SayuriDatabase database;
  final Workmanager? workmanager;

  static const taskName = 'sayuri.recommendations.maintenance';

  Timer? _timer;
  bool _configured = false;

  Future<void> ensureScheduled() async {
    if (_configured || kIsWeb) return;
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;
    _configured = true;
    if (defaultTargetPlatform == TargetPlatform.android) {
      final manager = workmanager ?? Workmanager();
      await manager.initialize(backupCallbackDispatcher);
      await manager.registerPeriodicTask(
        taskName,
        taskName,
        frequency: const Duration(hours: 24),
        existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
        constraints: Constraints(networkType: NetworkType.notRequired),
      );
    } else {
      unawaited(runRecommendationMaintenance(database: database));
      _timer = Timer.periodic(
        const Duration(hours: 6),
        (_) => unawaited(runRecommendationMaintenance(database: database)),
      );
    }
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

final recommendationSchedulerProvider = Provider<RecommendationScheduler>((ref) {
  final scheduler = RecommendationScheduler(database: ref.read(databaseProvider));
  unawaited(scheduler.ensureScheduled());
  ref.onDispose(scheduler.dispose);
  return scheduler;
});

final homeDiscoveredModesProvider = Provider<List<ListeningMode>>((ref) {
  final prefs = ref.watch(sharedPreferencesProvider);
  final snapshot = RecommendationSnapshot.fromJsonString(
    prefs.getString(recommendationSnapshotKey),
  );
  if (snapshot != null && snapshot.modes.isNotEmpty) return snapshot.modes;
  final songs = ref.watch(allSongsProvider).valueOrNull ?? const <Song>[];
  final events = ref.watch(homeEventsProvider).valueOrNull ?? const <ListeningEvent>[];
  return discoverListeningModes(songs, events);
});
