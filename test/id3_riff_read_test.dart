import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

/// ID3v2 syncsafe integers use seven bits per byte.
Uint8List _syncSafe(int value) => Uint8List(4)
  ..[0] = (value >> 21) & 0x7F
  ..[1] = (value >> 14) & 0x7F
  ..[2] = (value >> 7) & 0x7F
  ..[3] = value & 0x7F;

Uint8List _frame(String id, List<int> body) {
  final frame = Uint8List(10 + body.length);
  frame.setRange(0, 4, ascii.encode(id));
  frame.setRange(4, 8, _syncSafe(body.length));
  frame.setRange(10, frame.length, body);
  return frame;
}

Uint8List _textFrame(String id, String text) =>
    _frame(id, [3, ...utf8.encode(text)]);

/// An ID3v2.4 tag: 10-byte header, then the frames.
Uint8List _id3Tag(List<Uint8List> frames) {
  final body = BytesBuilder(copy: false);
  for (final frame in frames) {
    body.add(frame);
  }
  final bodyBytes = body.toBytes();
  return (BytesBuilder(copy: false)
        ..add(ascii.encode('ID3'))
        ..add([4, 0, 0])
        ..add(_syncSafe(bodyBytes.length))
        ..add(bodyBytes))
      .toBytes();
}

/// An MP3 whose tag carries a 4 MB PRIV frame between the frames the reader
/// wants, followed by megabytes of audio.
Uint8List _mp3WithLargeFrame() {
  final tag = _id3Tag([
    _textFrame('TIT2', 'Bounded'),
    // Junk a real tagger can leave behind: large, and of no use to the player.
    _frame('PRIV', Uint8List(4 * 1024 * 1024)),
    _textFrame('TALB', 'Skipped frames'),
    _textFrame('TPE1', 'Sayuri'),
  ]);
  final builder = BytesBuilder(copy: false)
    ..add(tag)
    ..add(Uint8List(2 * 1024 * 1024));
  return builder.toBytes();
}

/// A RIFF/WAVE file with a 4 MB `data` chunk before the `ID3 ` chunk.
Uint8List _riffChunk(String id, Uint8List body) {
  final padded =
      body.length.isOdd ? (Uint8List(body.length + 1)..setAll(0, body)) : body;
  final chunk = Uint8List(8 + padded.length);
  chunk.setRange(0, 4, ascii.encode(id));
  ByteData.sublistView(chunk).setUint32(4, body.length, Endian.little);
  chunk.setRange(8, chunk.length, padded);
  return chunk;
}

Uint8List _wavWithId3() {
  final tag = _id3Tag([
    _textFrame('TIT2', 'Riff'),
    _textFrame('TPE1', 'Sayuri'),
  ]);
  final body = (BytesBuilder(copy: false)
        ..add(ascii.encode('WAVE'))
        ..add(_riffChunk('fmt ', Uint8List(16)))
        ..add(_riffChunk('data', Uint8List(4 * 1024 * 1024)))
        ..add(_riffChunk('ID3 ', tag)))
      .toBytes();
  final riff = Uint8List(8 + body.length);
  riff.setRange(0, 4, ascii.encode('RIFF'));
  ByteData.sublistView(riff).setUint32(4, body.length, Endian.little);
  riff.setRange(8, riff.length, body);
  return riff;
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sayuri-id3-read');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('an MP3 tag read skips frames it does not use', () async {
    final file = File('${temp.path}/big.mp3')
      ..writeAsBytesSync(_mp3WithLargeFrame());
    expect(file.lengthSync(), greaterThan(6 * 1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.container, 'ID3v2.4');
    expect(tags.title, 'Bounded');
    // Read after the skipped frame, so the walk continued past it.
    expect(tags.album, 'Skipped frames');
    expect(tags.artist, 'Sayuri');

    // The header and the text frames only: the 4 MB PRIV frame and the audio
    // are seeked over, not read. The counter must also have seen the reads at
    // all, otherwise a whole-tag read would pass this check with a zero.
    expect(TagIO.lastBytesRead, greaterThan(0));
    expect(TagIO.lastBytesRead, lessThan(16 * 1024));
  });

  test('a RIFF tag read walks chunks instead of reading the audio', () async {
    final file = File('${temp.path}/big.wav')..writeAsBytesSync(_wavWithId3());
    expect(file.lengthSync(), greaterThan(4 * 1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.container, 'ID3v2.4');
    expect(tags.title, 'Riff');
    expect(tags.artist, 'Sayuri');

    // Chunk headers plus the ID3 chunk, not the 4 MB data chunk.
    expect(TagIO.lastBytesRead, greaterThan(0));
    expect(TagIO.lastBytesRead, lessThan(16 * 1024));
  });
}
