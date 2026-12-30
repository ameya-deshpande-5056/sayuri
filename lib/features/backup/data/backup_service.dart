import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/app_version.dart';
import '../../../core/database/sayuri_database.dart';
import '../../../core/settings/app_settings.dart';

/// The current backup format version. Bump when the JSON shape changes.
const int backupVersion = 1;

/// A portable backup bundle.
///
/// Songs are referenced by absolute path so a backup can be restored onto a
/// device where the library was scanned in a different order.
class BackupBundle {
  const BackupBundle({
    required this.version,
    required this.exportedAt,
    required this.settings,
    required this.playlists,
    required this.pinnedItems,
    required this.playEvents,
    required this.favorites,
    required this.folderRules,
    this.appVersion = appVersionFallback,
  });

  final int version;
  final String appVersion;
  final DateTime exportedAt;
  final AppSettings settings;
  final List<BackupPlaylist> playlists;
  final List<BackupPin> pinnedItems;
  final List<BackupPlayEvent> playEvents;
  final List<String> favorites;
  final Map<String, bool> folderRules;

  Map<String, Object?> toJson() => {
        'version': version,
        'appVersion': appVersion,
        'exportedAt': exportedAt.toIso8601String(),
        'settings': settings.toJson(),
        'playlists': playlists.map((e) => e.toJson()).toList(),
        'pinnedItems': pinnedItems.map((e) => e.toJson()).toList(),
        'playEvents': playEvents.map((e) => e.toJson()).toList(),
        'favorites': favorites,
        'folderRules': folderRules,
      };

  String encode() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory BackupBundle.fromJson(Map<String, Object?> json) {
    final version = json['version'] as int? ?? 1;
    if (version > backupVersion) {
      throw BackupFormatException(
        'This backup was created by a newer version of Sayuri '
        '(format v$version). Update the app to restore it.',
      );
    }
    final playlists = <BackupPlaylist>[];
    for (final entry in (json['playlists'] as List? ?? const [])) {
      playlists.add(BackupPlaylist.fromJson((entry as Map).cast<String, Object?>()));
    }
    final pins = <BackupPin>[];
    for (final entry in (json['pinnedItems'] as List? ?? const [])) {
      pins.add(BackupPin.fromJson((entry as Map).cast<String, Object?>()));
    }
    final events = <BackupPlayEvent>[];
    for (final entry in (json['playEvents'] as List? ?? const [])) {
      events.add(BackupPlayEvent.fromJson((entry as Map).cast<String, Object?>()));
    }
    return BackupBundle(
      version: version,
      appVersion: json['appVersion'] as String? ?? 'unknown',
      exportedAt: DateTime.tryParse(json['exportedAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      settings: json['settings'] is Map
          ? AppSettings.fromJson((json['settings'] as Map).cast<String, Object?>())
          : AppSettings(),
      playlists: playlists,
      pinnedItems: pins,
      playEvents: events,
      favorites: (json['favorites'] as List?)?.whereType<String>().toList() ?? const [],
      folderRules: (json['folderRules'] as Map?)?.map(
            (key, value) => MapEntry('$key', value == true),
          ) ??
          const {},
    );
  }
}

class BackupPlaylist {
  const BackupPlaylist({
    required this.name,
    this.description,
    this.isFavorite = false,
    this.songPaths = const [],
  });

  final String name;
  final String? description;
  final bool isFavorite;
  final List<String> songPaths;

  Map<String, Object?> toJson() => {
        'name': name,
        'description': description,
        'isFavorite': isFavorite,
        'songPaths': songPaths,
      };

  factory BackupPlaylist.fromJson(Map<String, Object?> json) => BackupPlaylist(
        name: json['name'] as String? ?? 'Untitled',
        description: json['description'] as String?,
        isFavorite: json['isFavorite'] as bool? ?? false,
        songPaths:
            (json['songPaths'] as List?)?.whereType<String>().toList() ?? const [],
      );
}

class BackupPin {
  const BackupPin({required this.type, required this.itemId});

  final String type;
  final String itemId;

  Map<String, Object?> toJson() => {'type': type, 'itemId': itemId};

  factory BackupPin.fromJson(Map<String, Object?> json) => BackupPin(
        type: json['type'] as String? ?? '',
        itemId: json['itemId'] as String? ?? '',
      );
}

class BackupPlayEvent {
  const BackupPlayEvent({
    required this.songPath,
    required this.playedAt,
    required this.listenedMs,
    required this.completed,
  });

  final String songPath;
  final DateTime playedAt;
  final int listenedMs;
  final bool completed;

  Map<String, Object?> toJson() => {
        'songPath': songPath,
        'playedAt': playedAt.toIso8601String(),
        'listenedMs': listenedMs,
        'completed': completed,
      };

  factory BackupPlayEvent.fromJson(Map<String, Object?> json) => BackupPlayEvent(
        songPath: json['songPath'] as String? ?? '',
        playedAt: DateTime.tryParse(json['playedAt'] as String? ?? '') ??
            DateTime.fromMillisecondsSinceEpoch(0),
        listenedMs: json['listenedMs'] as int? ?? 0,
        completed: json['completed'] as bool? ?? false,
      );
}

class BackupFormatException implements Exception {
  BackupFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A backup file on disk.
class BackupFile {
  const BackupFile({required this.path, required this.createdAt, required this.sizeBytes});

  final String path;
  final DateTime createdAt;
  final int sizeBytes;

  String get name => p.basename(path);
}

/// Writes, lists and restores backups inside the app's private storage.
class BackupService {
  BackupService({required this.database, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  final SayuriDatabase database;
  final DateTime Function() _clock;

  Future<Directory> backupDirectory() async {
    final support = await getApplicationSupportDirectory();
    final directory = Directory(p.join(support.path, 'backups'));
    await directory.create(recursive: true);
    return directory;
  }

  /// Collects the current library state into a portable bundle.
  Future<BackupBundle> export(AppSettings settings) async {
    final songs = await database.songs();
    final byId = {for (final song in songs) song.id: song};
    final playlists = <BackupPlaylist>[];
    for (final playlist in await database.playlists()) {
      final playlistSongs = await database.playlistSongs(playlist.id);
      playlists.add(BackupPlaylist(
        name: playlist.name,
        description: playlist.description,
        isFavorite: playlist.isFavorite,
        songPaths: [for (final song in playlistSongs) song.path],
      ));
    }
    final pins = [
      for (final pin in await database.pinnedItems())
        BackupPin(type: pin.type, itemId: pin.itemId),
    ];
    final events = <BackupPlayEvent>[];
    for (final event in await database.eventsSince(
      DateTime.fromMillisecondsSinceEpoch(0),
    )) {
      final song = byId[event.songId];
      if (song == null) continue;
      events.add(BackupPlayEvent(
        songPath: song.path,
        playedAt: event.playedAt,
        listenedMs: event.listened.inMilliseconds,
        completed: event.completed,
      ));
    }
    return BackupBundle(
      version: backupVersion,
      appVersion: await loadAppVersion(),
      exportedAt: _clock(),
      settings: settings,
      playlists: playlists,
      pinnedItems: pins,
      playEvents: events,
      favorites: [for (final song in songs) if (song.isFavorite) song.path],
      folderRules: await database.folderRules(),
    );
  }

  /// Writes a backup atomically (temp file + rename) and returns the created file.
  Future<BackupFile> write(AppSettings settings) async {
    final bundle = await export(settings);
    final directory = await backupDirectory();
    final now = _clock();
    final stamp = _stamp(now);
    final file = File(p.join(directory.path, 'sayuri-$stamp.json'));
    final temp = File('${file.path}.tmp');
    try {
      await temp.writeAsString(bundle.encode(), flush: true);
      await temp.rename(file.path);
    } catch (_) {
      if (await temp.exists()) await temp.delete();
      rethrow;
    }
    final stat = await file.stat();
    return BackupFile(
      path: file.path,
      createdAt: now,
      sizeBytes: stat.size,
    );
  }

  Future<List<BackupFile>> list() async {
    final directory = await backupDirectory();
    final files = <BackupFile>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final stat = await entity.stat();
      files.add(BackupFile(
        path: entity.path,
        createdAt: stat.modified,
        sizeBytes: stat.size,
      ));
    }
    files.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return files;
  }

  Future<BackupBundle> read(String path) async {
    final file = File(path);
    if (!await file.exists()) {
      throw BackupFormatException('Backup not found: $path');
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      return BackupBundle.fromJson((decoded as Map).cast<String, Object?>());
    } on FormatException catch (error) {
      throw BackupFormatException('That file is not a Sayuri backup: ${error.message}');
    }
  }

  /// Restores a bundle atomically: playlists, pins, favourites, folder rules
  /// and play events. Re-restoring the same bundle deduplicates playlists by
  /// name and play events by `(songId, playedAt, listenedMs, completed)`, and
  /// preserves original `playedAt` timestamps.
  Future<RestoreReport> restore(BackupBundle bundle) async {
    var playlists = 0;
    var missing = 0;
    var events = 0;

    await database.transaction(() async {
      final songs = await database.songs();
      final byPath = {for (final song in songs) song.path: song};
      final existingPlaylists = {
        for (final pl in await database.playlists()) pl.name: pl.id,
      };
      final existingEvents = <String>{
        for (final event in await database.eventsSince(
          DateTime.fromMillisecondsSinceEpoch(0),
        ))
          _eventKey(
            event.songId,
            event.playedAt.millisecondsSinceEpoch,
            event.listened.inMilliseconds,
            event.completed,
          ),
      };

      for (final entry in bundle.playlists) {
        final existingId = existingPlaylists[entry.name];
        final id = existingId ??
            await database.createPlaylist(
              entry.name,
              description: entry.description,
            );
        existingPlaylists[entry.name] = id;
        if (entry.isFavorite) await database.setPlaylistFavorite(id, true);
        final ids = <int>[];
        for (final path in entry.songPaths) {
          final song = byPath[path];
          if (song == null) {
            missing++;
            continue;
          }
          ids.add(song.id);
        }
        await database.addToPlaylist(id, ids);
        playlists++;
      }

      for (final pin in bundle.pinnedItems) {
        await database.pin(pin.type, pin.itemId);
      }

      for (final path in bundle.favorites) {
        final song = byPath[path];
        if (song != null) await database.setFavorite(song.id, true);
      }

      for (final event in bundle.playEvents) {
        final song = byPath[event.songPath];
        if (song == null) continue;
        final key = _eventKey(
          song.id,
          event.playedAt.millisecondsSinceEpoch,
          event.listenedMs,
          event.completed,
        );
        if (!existingEvents.add(key)) continue;
        await database.recordPlay(
          song.id,
          listened: Duration(milliseconds: event.listenedMs),
          completed: event.completed,
          playedAt: event.playedAt,
        );
        events++;
      }

      for (final entry in bundle.folderRules.entries) {
        await database.setFolderBlacklisted(entry.key, entry.value);
      }
    });

    return RestoreReport(
      playlists: playlists,
      playEvents: events,
      missingSongs: missing,
      pinnedItems: bundle.pinnedItems.length,
      favorites: bundle.favorites.length,
    );
  }

  static String _eventKey(
    int songId,
    int playedAtMs,
    int listenedMs,
    bool completed,
  ) =>
      '$songId|$playedAtMs|$listenedMs|${completed ? 1 : 0}';

  String _stamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${time.year}${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}';
  }
}

class RestoreReport {
  const RestoreReport({
    required this.playlists,
    required this.playEvents,
    required this.missingSongs,
    required this.pinnedItems,
    required this.favorites,
  });

  final int playlists;
  final int playEvents;
  final int missingSongs;
  final int pinnedItems;
  final int favorites;

  String describe() {
    final parts = <String>[
      '$playlists playlists',
      '$playEvents plays',
      '$pinnedItems pins',
      '$favorites favourites',
      if (missingSongs > 0) '$missingSongs songs no longer on disk',
    ];
    return 'Restored ${parts.join(', ')}';
  }
}
