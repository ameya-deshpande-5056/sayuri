import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/library/data/artwork_cache.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

/// A real 1x1 PNG, so the cached cover is a decodable image.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Uint8List fakeMp3() {
  final bytes = Uint8List(2048);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = i % 251;
  }
  return bytes;
}

void main() {
  test('scan writes the embedded cover that artworkPath names', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_artwork_scan');
    addTearDown(() => root.deleteSync(recursive: true));

    final album = Directory(p.join(root.path, 'album'))..createSync();
    final song = File(p.join(album.path, 'song.mp3'))
      ..writeAsBytesSync(fakeMp3());
    TagIO.write(
      song,
      const AudioTags(title: 'Song', artist: 'Artist'),
      artwork: tinyPng,
      artworkMime: 'image/png',
    );

    // The default would be the app support directory; the injected cache is
    // the same code path path_provider serves on Windows.
    final cache = Directory(p.join(root.path, 'cache'));
    final scanner = MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: cache,
    );
    final result = await scanner.scan([root.path]);
    expect(result.added, 1);

    final artworkPath = (await db.songs()).single.artworkPath;
    expect(artworkPath, isNotNull);
    expect(p.isWithin(cache.path, artworkPath!), isTrue);
    final cover = File(artworkPath);
    expect(cover.existsSync(), isTrue);
    expect(cover.readAsBytesSync(), tinyPng);
  });

  test('tracks sharing a cover share one cached file', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_shared_cover');
    addTearDown(() => root.deleteSync(recursive: true));

    final album = Directory(p.join(root.path, 'album'))..createSync();
    for (final name in ['one.mp3', 'two.mp3', 'three.mp3']) {
      final song = File(p.join(album.path, name))..writeAsBytesSync(fakeMp3());
      TagIO.write(
        song,
        AudioTags(title: name, album: 'Album'),
        artwork: tinyPng,
        artworkMime: 'image/png',
      );
    }

    final cache = Directory(p.join(root.path, 'cache'));
    await MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: cache,
    ).scan([root.path]);

    final paths = {
      for (final song in await db.songs())
        if (song.artworkPath != null) song.artworkPath!,
    };
    // A path-keyed cache wrote one copy per song, which is what pushed app
    // data into the hundreds of megabytes.
    expect(paths, hasLength(1));
    expect(cache.listSync().whereType<File>(), hasLength(1));
  });

  test('an oversized embedded cover is downscaled before it is cached',
      () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_large_cover');
    addTearDown(() => root.deleteSync(recursive: true));

    // Noise does not compress, so this stands in for the full-resolution art
    // taggers embed; a flat image would fit in a few kilobytes anyway.
    final source = img.Image(width: 1200, height: 1200);
    var seed = 12345;
    for (final pixel in source) {
      seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
      pixel
        ..r = seed & 0xFF
        ..g = (seed >> 8) & 0xFF
        ..b = (seed >> 16) & 0xFF;
    }
    final original = img.encodeJpg(source, quality: 95);
    expect(original.length, greaterThan(200 * 1024));

    final song = File(p.join(root.path, 'song.mp3'))
      ..writeAsBytesSync(fakeMp3());
    TagIO.write(
      song,
      const AudioTags(album: 'Large'),
      artwork: original,
      artworkMime: 'image/jpeg',
    );

    final cache = Directory(p.join(root.path, 'cache'));
    await MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: cache,
    ).scan([root.path]);

    final artworkPath = (await db.songs()).single.artworkPath!;
    expect(p.extension(artworkPath), '.jpg');
    final cached = File(artworkPath).readAsBytesSync();
    expect(cached.length, lessThan(original.length));
    final decoded = img.decodeImage(cached)!;
    expect(decoded.width, artworkMaxDimension);
    expect(decoded.height, artworkMaxDimension);
  });

  test('a rescan deletes covers no song references', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_prune_cover');
    addTearDown(() => root.deleteSync(recursive: true));

    final kept = Directory(p.join(root.path, 'kept'))..createSync();
    final gone = Directory(p.join(root.path, 'gone'))..createSync();
    final otherCover = Uint8List.fromList([...tinyPng, 0xAA]);
    final keptSong = File(p.join(kept.path, 'kept.mp3'))
      ..writeAsBytesSync(fakeMp3());
    TagIO.write(keptSong, const AudioTags(album: 'Kept'),
        artwork: tinyPng, artworkMime: 'image/png');
    final goneSong = File(p.join(gone.path, 'gone.mp3'))
      ..writeAsBytesSync(fakeMp3());
    TagIO.write(goneSong, const AudioTags(album: 'Gone'),
        artwork: otherCover, artworkMime: 'image/png');

    final cache = Directory(p.join(root.path, 'cache'));
    MediaScanner scanner() => MediaScanner(
          database: db,
          probeDurations: false,
          artworkDirectory: cache,
        );
    await scanner().scan([root.path]);
    expect(cache.listSync().whereType<File>(), hasLength(2));

    goneSong.deleteSync();
    final result = await scanner().scan([root.path]);
    expect(result.removed, 1);

    final covers = cache.listSync().whereType<File>().toList();
    expect(covers, hasLength(1));
    final song = (await db.songs()).single;
    expect(song.album, 'Kept');
    expect(covers.single.path, song.artworkPath);
  });

  test('the folder cover is looked up once per folder, not once per song',
      () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_folder_once');
    addTearDown(() => root.deleteSync(recursive: true));

    final album = Directory(p.join(root.path, 'album'))..createSync();
    for (final name in ['one.mp3', 'two.mp3', 'three.mp3']) {
      File(p.join(album.path, name)).writeAsBytesSync(fakeMp3());
    }
    final folderCover = File(p.join(album.path, 'cover.jpg'))
      ..writeAsBytesSync(tinyPng);

    var lookups = 0;
    await MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: Directory(p.join(root.path, 'cache')),
      folderArtworkFinder: (folder) {
        lookups++;
        return MediaScanner.findFolderArtwork(folder);
      },
    ).scan([root.path]);

    // One directory listing for the whole album, not one per track.
    expect(lookups, 1);
    final songs = await db.songs();
    expect(songs, hasLength(3));
    expect(
      {for (final song in songs) song.artworkPath},
      {folderCover.path},
    );
  });

  test('scan falls back to a folder cover without copying it', () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final root = Directory.systemTemp.createTempSync('sayuri_folder_cover');
    addTearDown(() => root.deleteSync(recursive: true));

    final album = Directory(p.join(root.path, 'album'))..createSync();
    File(p.join(album.path, 'song.mp3')).writeAsBytesSync(fakeMp3());
    final folderCover = File(p.join(album.path, 'cover.jpg'))
      ..writeAsBytesSync(tinyPng);

    final scanner = MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: Directory(p.join(root.path, 'cache')),
    );
    await scanner.scan([root.path]);

    final artworkPath = (await db.songs()).single.artworkPath;
    expect(artworkPath, folderCover.path);
    expect(File(artworkPath!).existsSync(), isTrue);
  });
}
