import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/player/data/audio_engine.dart';

void main() {
  test('AudioFormat rejects video extensions and video magic bytes, accepts extensionless audio',
      () {
    // Video extensions rejected
    for (final ext in ['mp4', 'mkv', 'avi', 'webm', 'mov', 'wmv', 'flv', 'm4v', '3gp', 'ts']) {
      expect(AudioFormat.isSupported('clip.$ext'), isFalse, reason: '.$ext should be rejected');
      expect(AudioFormat.isVideoExtension('clip.$ext'), isTrue);
    }

    // Supported audio extensions accepted
    for (final ext in ['mp3', 'flac', 'wav', 'aac', 'm4a', 'ogg', 'opus', 'ape', 'wv', 'dsf']) {
      expect(AudioFormat.isSupported('track.$ext'), isTrue, reason: '.$ext should be supported');
    }

    // Misleading extension: MKV/WebM EBML bytes renamed to .mp3 -> rejected
    final ebmlHeader = Uint8List.fromList([0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81]);
    expect(AudioFormat.isSupportedAudioBytes(ebmlHeader, path: 'fake.mp3'), isFalse);

    // Misleading extension: AVI RIFF bytes renamed to .flac -> rejected
    final aviHeader = Uint8List.fromList('RIFF\x00\x00\x00\x00AVI '.codeUnits);
    expect(AudioFormat.isSupportedAudioBytes(aviHeader, path: 'fake.flac'), isFalse);

    // Misleading extension: MP4/M4V ftyp bytes renamed to .m4a -> rejected
    final m4vHeader = Uint8List.fromList([0, 0, 0, 20, ...'ftypM4V '.codeUnits]);
    expect(AudioFormat.isSupportedAudioBytes(m4vHeader, path: 'fake.m4a'), isFalse);

    // Missing extension: FLAC magic bytes on extensionless file -> accepted
    final flacHeader = Uint8List.fromList('fLaC\x00\x00\x00\x22'.codeUnits);
    expect(AudioFormat.isSupportedAudioBytes(flacHeader, path: 'track01'), isTrue);

    // Missing extension: ID3v2 magic bytes on extensionless file -> accepted
    final id3Header = Uint8List.fromList([0x49, 0x44, 0x33, 0x04, 0x00, 0x00, 0x00, 0x00]);
    expect(AudioFormat.isSupportedAudioBytes(id3Header, path: 'track02'), isTrue);

    // Missing extension: PNG image -> rejected
    final pngHeader = Uint8List.fromList([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
    expect(AudioFormat.isSupportedAudioBytes(pngHeader, path: 'cover'), isFalse);
  });

  test('MediaScanner indexes audio files only and excludes video files & video MediaStore MIME types',
      () async {
    final dir = Directory.systemTemp.createTempSync('sayuri_audio_only_');
    addTearDown(() => dir.deleteSync(recursive: true));

    // Legitimate audio files (with valid headers)
    File(p.join(dir.path, 'song.mp3'))
        .writeAsBytesSync([0x49, 0x44, 0x33, 0x03, 0, 0, 0, 0]);
    File(p.join(dir.path, 'song.flac'))
        .writeAsBytesSync('fLaC\x00\x00\x00\x22'.codeUnits);
    File(p.join(dir.path, 'song.wav'))
        .writeAsBytesSync('RIFF\x24\x00\x00\x00WAVE'.codeUnits);
    File(p.join(dir.path, 'song.ogg'))
        .writeAsBytesSync('OggS\x00\x02\x00\x00'.codeUnits);
    File(p.join(dir.path, 'song.m4a'))
        .writeAsBytesSync([0, 0, 0, 20, ...'ftypM4A '.codeUnits]);
    // Extensionless FLAC file
    File(p.join(dir.path, 'extensionless_audio'))
        .writeAsBytesSync('fLaC\x00\x00\x00\x22'.codeUnits);

    // Video files (should be excluded)
    File(p.join(dir.path, 'video.mp4'))
        .writeAsBytesSync([0, 0, 0, 20, ...'ftypmp42'.codeUnits]);
    File(p.join(dir.path, 'video.mkv'))
        .writeAsBytesSync([0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81]);
    File(p.join(dir.path, 'video.avi'))
        .writeAsBytesSync('RIFF\x00\x00\x00\x00AVI '.codeUnits);
    File(p.join(dir.path, 'video.webm'))
        .writeAsBytesSync([0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81]);
    // Video disguised with .mp3 extension
    File(p.join(dir.path, 'disguised.mp3'))
        .writeAsBytesSync([0x1A, 0x45, 0xDF, 0xA3, 0x9F, 0x42, 0x86, 0x81]);
    // Extensionless non-audio file
    File(p.join(dir.path, 'readme_no_ext')).writeAsStringSync('hello world');

    final db = SayuriDatabase.memory();
    addTearDown(db.close);
    final scanner = MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: dir,
    );

    await scanner.scan([dir.path]);
    final songs = await db.songs();
    final names = songs.map((s) => p.basename(s.path)).toSet();

    expect(
      names,
      containsAll([
        'song.mp3',
        'song.flac',
        'song.wav',
        'song.ogg',
        'song.m4a',
        'extensionless_audio',
      ]),
    );
    expect(names, isNot(contains('video.mp4')));
    expect(names, isNot(contains('video.mkv')));
    expect(names, isNot(contains('video.avi')));
    expect(names, isNot(contains('video.webm')));
    expect(names, isNot(contains('disguised.mp3')));
    expect(names, isNot(contains('readme_no_ext')));

    // Also verify scanFromEntries filters video MIME types
    final db2 = SayuriDatabase.memory();
    addTearDown(db2.close);
    final scanner2 = MediaScanner(
      database: db2,
      probeDurations: false,
      artworkDirectory: dir,
    );
    await scanner2.ingestMediaStoreEntries(
      [
        {
          'path': p.join(dir.path, 'a.mp3'),
          'title': 'Audio Track',
          'mimeType': 'audio/mpeg',
          'durationMs': 1000,
        },
        {
          'path': p.join(dir.path, 'b.mp4'),
          'title': 'Video Track',
          'mimeType': 'video/mp4',
          'durationMs': 1000,
        },
        {
          'path': p.join(dir.path, 'c.m4a'),
          'title': 'Disguised Video',
          'mimeType': 'video/mp4',
          'durationMs': 1000,
        },
      ],
      roots: [dir.path],
    );
    final msSongs = await db2.songs();
    expect(msSongs.map((s) => s.title).toList(), ['Audio Track']);
  });

  test('purgeNonAudioSongs removes existing video records while preserving audio records',
      () async {
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await db.upsertSong(const SongDraft(path: '/music/keep.mp3', title: 'Keep'));
    await db.upsertSong(const SongDraft(path: '/music/keep.flac', title: 'Keep2'));
    await db.upsertSong(const SongDraft(path: '/music/drop.mp4', title: 'Drop1'));
    await db.upsertSong(const SongDraft(path: '/music/drop.mkv', title: 'Drop2'));
    await db.upsertSong(const SongDraft(path: '/music/drop.avi', title: 'Drop3'));
    await db.upsertSong(const SongDraft(path: '/music/drop.webm', title: 'Drop4'));

    final deleted = await db.purgeNonAudioSongs();
    expect(deleted, 4);

    final remaining = await db.songs();
    expect(remaining.map((s) => s.title).toList(), ['Keep', 'Keep2']);
  });
}
