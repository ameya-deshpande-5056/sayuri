import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';

void main() {
  test('recursive scan skips .nomedia and blacklisted folders/songs', () async {
    final root = Directory.systemTemp.createTempSync('sayuri_scan_tree');
    addTearDown(() => root.deleteSync(recursive: true));

    final goodSub = Directory('${root.path}/Albums/Rock')
      ..createSync(recursive: true);
    final deepSong = File('${goodSub.path}/track1.mp3')
      ..writeAsBytesSync(List<int>.filled(32, 0));
    final hiddenSong = File('${goodSub.path}/hidden.mp3')
      ..writeAsBytesSync(List<int>.filled(32, 0));

    final nomediaDir = Directory('${root.path}/Ringtones')
      ..createSync(recursive: true);
    File('${nomediaDir.path}/.nomedia').writeAsStringSync('');
    File('${nomediaDir.path}/ring.mp3')
        .writeAsBytesSync(List<int>.filled(32, 0));

    final excludedDir = Directory('${root.path}/Podcasts')
      ..createSync(recursive: true);
    File('${excludedDir.path}/ep1.mp3')
        .writeAsBytesSync(List<int>.filled(32, 0));

    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    await db.setFolderBlacklisted(excludedDir.path, true);
    await db.setSongBlacklisted(hiddenSong.path, true);

    final scanner = MediaScanner(database: db, probeDurations: false);
    final result = await scanner.scan(
      [root.path],
      excluded: await db.blacklistedFolders(),
      excludedSongs: await db.blacklistedSongs(),
    );

    expect(result.added, 1);
    final songs = await db.songs();
    expect(songs.map((s) => s.path).toList(), [deepSong.path]);
  });

  test('blacklisting a folder or song removes existing entries immediately',
      () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await db.upsertSong(const SongDraft(path: '/music/a/1.mp3', title: '1'));
    await db.upsertSong(const SongDraft(path: '/music/a/2.mp3', title: '2'));
    await db.upsertSong(const SongDraft(path: '/music/b/3.mp3', title: '3'));

    await db.setSongBlacklisted('/music/b/3.mp3', true);
    await db.removeSongsByPath('/music/b/3.mp3');
    expect((await db.songs()).length, 2);
    expect(await db.blacklistedSongs(), {'/music/b/3.mp3'});

    await db.setFolderBlacklisted('/music/a', true);
    await db.removeSongsUnderFolder('/music/a');
    expect(await db.songs(), isEmpty);
    expect(await db.blacklistedFolders(), {'/music/a'});
  });

  test('scanning /music never prunes sibling /music2 entries', () async {
    final tmp = Directory.systemTemp.createTempSync('sayuri_prune_prefix');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final musicDir = Directory('${tmp.path}/music')..createSync();
    final music2Dir = Directory('${tmp.path}/music2')..createSync();

    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    await db.upsertSong(
      SongDraft(path: '${music2Dir.path}/ghost.mp3', title: 'Ghost'),
    );

    final scanner = MediaScanner(database: db, probeDurations: false);
    final result = await scanner.scan([musicDir.path]);

    expect(result.removed, 0);
    final remaining = await db.songs();
    expect(remaining.map((s) => s.path).toList(), ['${music2Dir.path}/ghost.mp3']);
  });
}
