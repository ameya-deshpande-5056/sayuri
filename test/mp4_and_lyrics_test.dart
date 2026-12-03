import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/lyrics/data/lrc.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

final _png = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

final _ffmpeg = _which('ffmpeg');
final _ffprobe = _which('ffprobe');

String? _which(String tool) {
  for (final path in ['/usr/bin', '/usr/local/bin', '/bin']) {
    final file = File('$path/$tool');
    if (file.existsSync()) return file.path;
  }
  return null;
}

File _encode(String name, List<String> args) {
  final directory = Directory.systemTemp.createTempSync('sayuri_mp4_tags');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}/$name');
  final result = Process.runSync(_ffmpeg!, [
    '-nostdin',
    '-loglevel',
    'error',
    '-y',
    '-f',
    'lavfi',
    '-i',
    'sine=frequency=440:duration=2',
    ...args,
    file.path,
  ]);
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return file;
}

void main() {
  const fullTags = AudioTags(
    title: 'New Genesis',
    artist: 'Ado',
    albumArtist: 'Ado',
    album: 'Uta Songs',
    genre: 'J-Pop',
    year: 2022,
    trackNumber: 1,
    discNumber: 1,
    replayGainTrack: -4.5,
    replayGainAlbum: -5.2,
    lyrics: '[00:05.00]First line\n[00:10.50]Second line',
  );

  test(
    'M4A round-trips tags, artwork, lyrics and still decodes',
    () {
      final file = _encode('track.m4a', ['-c:a', 'aac', '-b:a', '96k']);
      TagIO.write(
        file,
        fullTags,
        artwork: Uint8List.fromList(_png),
        artworkMime: 'image/png',
      );

      final readBack = TagIO.read(file);
      expect(readBack.container, 'MP4');
      expect(readBack.title, 'New Genesis');
      expect(readBack.artist, 'Ado');
      expect(readBack.albumArtist, 'Ado');
      expect(readBack.album, 'Uta Songs');
      expect(readBack.genre, 'J-Pop');
      expect(readBack.year, 2022);
      expect(readBack.trackNumber, 1);
      expect(readBack.discNumber, 1);
      expect(readBack.replayGainTrack, closeTo(-4.5, 0.01));
      expect(readBack.replayGainAlbum, closeTo(-5.2, 0.01));
      expect(readBack.lyrics, '[00:05.00]First line\n[00:10.50]Second line');
      expect(readBack.artwork, _png);
      expect(readBack.artworkMime, 'image/png');
      expect(readBack.duration, isNotNull);
      expect(readBack.duration!.inMilliseconds, greaterThan(1500));

      // Verify ffprobe sees the tags and ffmpeg decodes the audio cleanly.
      final probe = Process.runSync(_ffprobe!, [
        '-v',
        'error',
        '-show_entries',
        'format_tags',
        '-of',
        'json',
        file.path,
      ]);
      expect(probe.exitCode, 0, reason: '${probe.stderr}');
      final json = jsonDecode(probe.stdout as String) as Map<String, dynamic>;
      final tags =
          ((json['format'] as Map)['tags'] as Map).cast<String, dynamic>();
      expect(tags['title'], 'New Genesis');
      expect(tags['artist'], 'Ado');
      expect(tags['album'], 'Uta Songs');

      final decode = Process.runSync(_ffmpeg!, [
        '-nostdin',
        '-v',
        'error',
        '-i',
        file.path,
        '-f',
        'null',
        '-',
      ]);
      expect(decode.exitCode, 0, reason: '${decode.stderr}');

      // Rewrite a second time to verify chunk-offset shifting / padding.
      TagIO.write(file, fullTags.copyWith(title: 'Updated Genesis'));
      expect(TagIO.read(file).title, 'Updated Genesis');
    },
    skip: _ffmpeg == null || _ffprobe == null
        ? 'ffmpeg/ffprobe not installed'
        : false,
  );

  test('ID3v2 round-trips USLT and synced SYLT lyrics', () {
    final directory = Directory.systemTemp.createTempSync('sayuri_id3_lyrics');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/song.mp3')
      ..writeAsBytesSync(Uint8List(256));

    // Unsynced USLT.
    TagIO.write(
      file,
      const AudioTags(title: 'Plain', lyrics: 'Line one\nLine two'),
    );
    expect(TagIO.read(file).lyrics, 'Line one\nLine two');

    // Synced SYLT + USLT.
    TagIO.write(
      file,
      const AudioTags(
        title: 'Synced',
        lyrics: '[00:01.20]Hello\n[00:04.50]World',
      ),
    );
    final readBack = TagIO.read(file);
    final parsed = LrcParser.parse(readBack.lyrics ?? '');
    expect(parsed.isSynced, isTrue);
    expect(parsed.lines.length, 2);
    expect(parsed.lines[0].text, 'Hello');
    expect(parsed.lines[0].time, const Duration(milliseconds: 1200));
    expect(parsed.lines[1].text, 'World');
    expect(parsed.lines[1].time, const Duration(milliseconds: 4500));
  });

  test(
    'FLAC and Ogg Vorbis round-trip embedded LYRICS',
    () {
      final flac = _encode('track.flac', ['-c:a', 'flac']);
      TagIO.write(
        flac,
        const AudioTags(title: 'Flac', lyrics: '[00:02.00]Sing along'),
      );
      expect(TagIO.read(flac).lyrics, '[00:02.00]Sing along');

      final ogg = _encode('track.ogg', ['-c:a', 'libvorbis']);
      TagIO.write(
        ogg,
        const AudioTags(title: 'Ogg', lyrics: '[00:03.00]Ogg line'),
      );
      expect(TagIO.read(ogg).lyrics, '[00:03.00]Ogg line');
    },
    skip: _ffmpeg == null ? 'ffmpeg not installed' : false,
  );

  test('MediaScanner.findFolderArtwork locates cover.jpg and ignores empty dirs', () {
    final dir = Directory.systemTemp.createTempSync('sayuri_cover');
    addTearDown(() => dir.deleteSync(recursive: true));

    expect(MediaScanner.findFolderArtwork(dir), isNull);

    final cover = File('${dir.path}/Cover.JPG')..writeAsBytesSync([1, 2, 3]);
    expect(MediaScanner.findFolderArtwork(dir), cover.path);
  });

  test('reads real M4A tags from reference library if present', () {
    final sample = File(
      '/home/ameya/Music/Ado - UTAS SONGS ONE PIECE FILM RED/01 - Ado - New Genesis.m4a',
    );
    if (!sample.existsSync()) return;
    final tags = TagIO.read(sample);
    expect(tags.container, 'MP4');
    expect(tags.title, isNotEmpty);
    expect(tags.duration, isNotNull);
  });
}
