import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

/// A valid 1x1 transparent PNG, used to prove artwork embedding.
final _png = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
];

const _tags = AudioTags(
  title: 'Tagged title',
  artist: 'Tagged artist',
  albumArtist: 'Album artist',
  album: 'Tagged album',
  genre: 'J-Pop',
  year: 2026,
  trackNumber: 3,
  discNumber: 2,
  replayGainTrack: -5.25,
  replayGainAlbum: -6.5,
);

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
  final directory = Directory.systemTemp.createTempSync('sayuri_tags');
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

String? _probeTag(File file, String key, {bool stream = false}) {
  final result = Process.runSync(_ffprobe!, [
    '-v',
    'error',
    '-show_entries',
    stream ? 'stream_tags=$key' : 'format_tags=$key',
    '-of',
    'default=noprint_wrappers=1:nokey=1',
    file.path,
  ]);
  final text = (result.stdout as String).trim();
  return text.isEmpty ? null : text;
}

int? _decode(File file) => Process.runSync(_ffmpeg!, [
      '-nostdin',
      '-v',
      'error',
      '-i',
      file.path,
      '-map',
      '0:a:0',
      '-f',
      'null',
      '-',
    ]).exitCode;

void main() {
  final available = _ffmpeg != null && _ffprobe != null;

  test('FLAC round-trips every field, artwork and the audio payload',
      () async {
    final file = _encode('one.flac', ['-c:a', 'flac']);
    TagIO.write(
      file,
      _tags,
      artwork: Uint8List.fromList(_png),
      artworkMime: 'image/png',
    );

    final read = TagIO.read(file);
    expect(read.container, 'FLAC');
    expect(read.title, 'Tagged title');
    expect(read.artist, 'Tagged artist');
    expect(read.album, 'Tagged album');
    expect(read.genre, 'J-Pop');
    expect(read.year, 2026);
    expect(read.trackNumber, 3);
    expect(read.discNumber, 2);
    expect(read.replayGainTrack, closeTo(-5.25, 0.01));
    expect(read.artwork, isNotNull);
    expect(read.artworkMime, 'image/png');
    expect(read.duration!.inMilliseconds, closeTo(2000, 100));

    expect(_probeTag(file, 'TITLE'), 'Tagged title');
    expect(_probeTag(file, 'ARTIST'), 'Tagged artist');
    expect(_decode(file), 0, reason: 'the retagged FLAC must still decode');
  }, skip: !available);

  test('rewriting FLAC tags twice replaces instead of stacking them',
      () async {
    final file = _encode('twice.flac', ['-c:a', 'flac']);
    TagIO.write(file, const AudioTags(title: 'First'));
    TagIO.write(file, const AudioTags(title: 'Second', album: 'Only album'));

    final read = TagIO.read(file);
    expect(read.title, 'Second');
    expect(read.album, 'Only album');
    expect(_decode(file), 0);
  }, skip: !available);

  test('Ogg Vorbis round-trips tags, artwork and still decodes', () async {
    final file = _encode('one.ogg', ['-c:a', 'libvorbis', '-q:a', '3']);
    TagIO.write(
      file,
      _tags,
      artwork: Uint8List.fromList(_png),
      artworkMime: 'image/png',
    );

    final read = TagIO.read(file);
    expect(read.container, 'OGG Vorbis');
    expect(read.title, 'Tagged title');
    expect(read.artist, 'Tagged artist');
    expect(read.album, 'Tagged album');
    expect(read.trackNumber, 3);
    expect(read.artwork, isNotNull);

    // Ogg keeps Vorbis comments as stream tags, not container tags.
    expect(_probeTag(file, 'TITLE', stream: true), 'Tagged title');
    expect(_decode(file), 0, reason: 'the retagged Ogg must still decode');
  }, skip: !available);

  test('Opus round-trips tags and still decodes', () async {
    final file = _encode('one.opus', ['-c:a', 'libopus']);
    TagIO.write(file, const AudioTags(title: 'Opus title', artist: 'Opus artist'));

    final read = TagIO.read(file);
    expect(read.title, 'Opus title');
    expect(read.artist, 'Opus artist');
    expect(_decode(file), 0, reason: 'the retagged Opus must still decode');
  }, skip: !available);
}
