import '../../../core/database/sayuri_database.dart';

/// Imports playlists the device's MediaStore knows about (G46).
///
/// Android exposes playlists from other apps through `MediaStore.Audio.Playlists`.
/// The native side returns each playlist's name and member paths; this maps the
/// paths onto library songs and creates a normal Sayuri playlist, so an external
/// playlist becomes editable and playable like an imported M3U.
class MediaStorePlaylistImport {
  const MediaStorePlaylistImport._();

  /// Returns the playlists that were created (with their song count).
  static Future<List<({String name, int songs})>> importAll(
    SayuriDatabase database,
    List<Map<dynamic, dynamic>> playlists,
  ) async {
    if (playlists.isEmpty) return const [];
    final songs = await database.songs();
    final idByPath = {for (final song in songs) song.path: song.id};
    final existing = (await database.playlists()).map((p) => p.name).toSet();
    final created = <({String name, int songs})>[];

    for (final playlist in playlists) {
      final name = '${playlist['name'] ?? ''}'.trim();
      if (name.isEmpty || existing.contains(name)) continue;
      final members = (playlist['members'] as List?)
              ?.map((member) => '$member')
              .toList() ??
          const <String>[];
      final ids = <int>[
        for (final path in members)
          if (idByPath[path] != null) idByPath[path]!,
      ];
      if (ids.isEmpty) continue;
      final id = await database.createPlaylist(name);
      await database.addToPlaylist(id, ids);
      existing.add(name);
      created.add((name: name, songs: ids.length));
    }
    return created;
  }
}
