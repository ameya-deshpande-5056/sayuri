import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';
import 'package:sayuri/features/tags/data/vorbis_tag_writer.dart';

Uint8List _page({
  required int sequence,
  required List<int> lacing,
  required Uint8List body,
  int granule = 0,
  bool bos = false,
  bool eos = false,
}) {
  final page = Uint8List(27 + lacing.length + body.length);
  page.setRange(0, 4, ascii.encode('OggS'));
  page[5] = (bos ? 0x02 : 0x00) | (eos ? 0x04 : 0x00);
  ByteData.sublistView(page, 6, 14).setUint64(0, granule, Endian.little);
  ByteData.sublistView(page, 14, 18).setUint32(0, 1, Endian.little); // serial
  ByteData.sublistView(page, 18, 22).setUint32(0, sequence, Endian.little);
  // The checksum is not verified by the reader; the writer recomputes it.
  page[26] = lacing.length;
  page.setRange(27, 27 + lacing.length, lacing);
  page.setRange(27 + lacing.length, page.length, body);
  return page;
}

List<int> _lacingFor(int bytes) {
  final lacing = <int>[];
  var remaining = bytes;
  while (remaining >= 255) {
    lacing.add(255);
    remaining -= 255;
  }
  lacing.add(remaining);
  return lacing;
}

/// Splits one packet across as many pages as its lacing needs.
List<Uint8List> _packetPages(
  Uint8List packet, {
  required int firstSequence,
  bool bos = false,
}) {
  final laces = _lacingFor(packet.length);
  final pages = <Uint8List>[];
  var index = 0;
  var consumed = 0;
  var sequence = firstSequence;
  while (index < laces.length) {
    final end = index + 255 < laces.length ? index + 255 : laces.length;
    final pageLaces = laces.sublist(index, end);
    index = end;
    final size = pageLaces.fold<int>(0, (sum, lace) => sum + lace);
    pages.add(_page(
      sequence: sequence++,
      lacing: pageLaces,
      body: Uint8List.sublistView(packet, consumed, consumed + size),
      bos: bos && pages.isEmpty,
    ));
    consumed += size;
  }
  return pages;
}

Uint8List _opusHead(int inputRate) {
  final packet = Uint8List(19);
  packet.setRange(0, 8, ascii.encode('OpusHead'));
  packet[8] = 1;
  packet[9] = 2;
  ByteData.sublistView(packet).setUint32(12, inputRate, Endian.little);
  return packet;
}

Uint8List _opusTags(AudioTags tags, {Uint8List? artwork}) {
  final body = VorbisTagWriter.commentBody(
    tags,
    artwork: artwork,
    artworkMime: artwork == null ? null : 'image/jpeg',
  );
  return (BytesBuilder(copy: false)
        ..add(ascii.encode('OpusTags'))
        ..add(body))
      .toBytes();
}

/// An Ogg Opus file with [audioBytes] of audio pages after the headers.
Uint8List _opusFile(
  AudioTags tags, {
  int seconds = 120,
  int audioBytes = 20 * 1024 * 1024,
  Uint8List? artwork,
}) {
  final builder = BytesBuilder(copy: false);
  final identPages = _packetPages(_opusHead(44100), firstSequence: 0, bos: true);
  for (final page in identPages) {
    builder.add(page);
  }
  final tagPages = _packetPages(
    _opusTags(tags, artwork: artwork),
    firstSequence: identPages.length,
  );
  for (final page in tagPages) {
    builder.add(page);
  }
  var sequence = identPages.length + tagPages.length;
  var written = 0;
  while (written < audioBytes) {
    const chunk = 60000;
    builder.add(_page(
      sequence: sequence++,
      lacing: _lacingFor(chunk),
      body: Uint8List(chunk),
      granule: written,
    ));
    written += chunk;
  }
  builder.add(_page(
    sequence: sequence++,
    lacing: _lacingFor(1000),
    body: Uint8List(1000),
    granule: 48000 * seconds,
    eos: true,
  ));
  return builder.toBytes();
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sayuri-ogg-write');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('retagging a large Ogg streams pages instead of buffering the file',
      () async {
    final file = File('${temp.path}/big.opus')
      ..writeAsBytesSync(_opusFile(const AudioTags(title: 'Before')));
    expect(file.lengthSync(), greaterThan(20 * 1024 * 1024));

    TagIO.write(file, const AudioTags(title: 'After', artist: 'Sayuri'));

    // One page, then a 1 MiB chunked copy of the untouched tail: no read is
    // anywhere near the 20 MB file size.
    expect(VorbisTagWriter.lastLargestRead, greaterThan(0));
    expect(VorbisTagWriter.lastLargestRead, lessThanOrEqualTo(1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.title, 'After');
    expect(tags.artist, 'Sayuri');
    // The audio pages, their granule and their end-of-stream flag survive.
    expect(tags.duration, const Duration(seconds: 120));
  });

  test('a rewrite that changes the header page count shifts the audio pages',
      () async {
    final file = File('${temp.path}/cover.opus')
      ..writeAsBytesSync(_opusFile(
        const AudioTags(title: 'Before'),
        audioBytes: 2 * 1024 * 1024,
      ));
    final cover = Uint8List.fromList(
      List<int>.generate(2 * 1024 * 1024, (i) => i % 251),
    );

    // The new comment spans many more pages than the old one, so every audio
    // page sequence has to be renumbered.
    TagIO.write(
      file,
      const AudioTags(title: 'With cover', artist: 'Sayuri'),
      artwork: cover,
      artworkMime: 'image/jpeg',
    );

    expect(VorbisTagWriter.lastLargestRead, lessThan(128 * 1024));
    final tags = TagIO.read(file);
    expect(tags.title, 'With cover');
    expect(tags.artist, 'Sayuri');
    expect(tags.artwork, cover);
    expect(tags.duration, const Duration(seconds: 120));
  });
}
