import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'queue.dart';

/// Preference key storing the last active playback queue and position.
const persistedQueueKey = 'sayuri.queue.v1';

/// Serializable snapshot of the active playback queue and cursor.
class PersistedQueueSnapshot {
  const PersistedQueueSnapshot({
    required this.songIds,
    required this.index,
    required this.repeat,
    required this.shuffle,
    required this.positionMs,
    this.sourceLabel = 'Library',
  });

  final List<int> songIds;
  final int index;
  final RepeatMode repeat;
  final ShuffleMode shuffle;
  final int positionMs;
  final String sourceLabel;

  Map<String, Object?> toJson() => {
        'songIds': songIds,
        'index': index,
        'repeat': repeat.name,
        'shuffle': shuffle.name,
        'positionMs': positionMs,
        'sourceLabel': sourceLabel,
      };

  String encode() => jsonEncode(toJson());

  static PersistedQueueSnapshot? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return fromJson(decoded.cast<String, Object?>());
    } catch (_) {
      return null;
    }
  }

  static PersistedQueueSnapshot? fromJson(Map<String, Object?> json) {
    final rawIds = json['songIds'];
    if (rawIds is! List) return null;
    final songIds = rawIds.whereType<num>().map((n) => n.toInt()).toList();
    if (songIds.isEmpty) return null;
    final rawIndex = (json['index'] as num?)?.toInt() ?? 0;
    final index = rawIndex.clamp(0, songIds.length - 1);
    final rawPos = (json['positionMs'] as num?)?.toInt() ?? 0;
    final repeatName = json['repeat'] as String?;
    final shuffleName = json['shuffle'] as String?;
    final repeat = RepeatMode.values.firstWhere(
      (m) => m.name == repeatName,
      orElse: () => RepeatMode.off,
    );
    final shuffle = ShuffleMode.values.firstWhere(
      (m) => m.name == shuffleName,
      orElse: () => ShuffleMode.off,
    );
    final sourceLabel = json['sourceLabel'] as String? ?? 'Library';
    return PersistedQueueSnapshot(
      songIds: songIds,
      index: index,
      repeat: repeat,
      shuffle: shuffle,
      positionMs: rawPos < 0 ? 0 : rawPos,
      sourceLabel: sourceLabel,
    );
  }
}

/// Reads and writes [PersistedQueueSnapshot] in [SharedPreferences].
class QueuePersistence {
  const QueuePersistence(this._prefs);

  final SharedPreferences _prefs;

  PersistedQueueSnapshot? load() =>
      PersistedQueueSnapshot.decode(_prefs.getString(persistedQueueKey));

  Future<void> save(PersistedQueueSnapshot snapshot) async {
    await _prefs.setString(persistedQueueKey, snapshot.encode());
  }

  Future<void> clear() async {
    await _prefs.remove(persistedQueueKey);
  }
}
