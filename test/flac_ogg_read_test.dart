import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';
import 'package:sayuri/features/tags/data/vorbis_tag_writer.dart';

Uint8List _flacBlockHeader(int type, int size, {required bool last}) =>
    Uint8List(4)
      ..[0] = (last ? 0x80 : 0x00) | (type & 0x7F)
      ..[1] = (size >> 16) & 0xFF
      ..[2] = (size >> 8) & 0xFF
      ..[3] = size & 0xFF;

/// A FLAC file whose metadata carries [tags] and [artwork], followed by a
/// multi-megabyte padding block and audio payload that a tag read must skip.
Uint8List _flacFile(
  AudioTags tags,
  Uint8List artwork, {
  int padding = 3 * 1024 * 1024,
  int audio = 4 * 1024 * 1024,
}) {
  final comment = VorbisTagWriter.commentBody(tags);
  final picture = VorbisTagWriter.buildPictureBlock(artwork, 'image/jpeg');
  final builder = BytesBuilder(copy: false)
    ..add(ascii.encode('fLaC'))
    // STREAMINFO first, as every FLAC requires.
    ..add(_flacBlockHeader(0, 34, last: false))
    ..add(Uint8List(34))
    // PADDING: legally megabytes, and never read.
    ..add(_flacBlockHeader(1, padding, last: false))
    ..add(Uint8List(padding))
    ..add(_flacBlockHeader(4, comment.length, last: false))
    ..add(comment)
    ..add(_flacBlockHeader(6, picture.length, last: true))
    ..add(picture)
    ..add(Uint8List(audio));
  return builder.toBytes();
}

Uint8List _page({
  required int sequence,
  required List<int> lacing,
  required Uint8List body,
  int granule = 0,
  bool bos = false,
  bool eos = false,
  bool continued = false,
}) {
  final page = Uint8List(27 + lacing.length + body.length);
  page.setRange(0, 4, ascii.encode('OggS'));
  page[5] = (continued ? 0x01 : 0x00) |
      (bos ? 0x02 : 0x00) |
      (eos ? 0x04 : 0x00);
  ByteData.sublistView(page, 6, 14).setUint64(0, granule, Endian.little);
  ByteData.sublistView(page, 14, 18).setUint32(0, 1, Endian.little); // serial
  ByteData.sublistView(page, 18, 22).setUint32(0, sequence, Endian.little);
  // The checksum stays zero: the reader does not verify pages.
  page[26] = lacing.length;
  page.setRange(27, 27 + lacing.length, lacing);
  page.setRange(27 + lacing.length, page.length, body);
  return page;
}

/// The lacing values of [bytes], with the terminating lace a packet needs.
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

/// Splits one packet across as many pages as its lacing needs, so a comment
/// packet with a multi-megabyte cover is encoded the way a real encoder does.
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
      continued: pages.isNotEmpty,
    ));
    consumed += size;
  }
  return pages;
}

Uint8List _audioPage({
  required int sequence,
  required int granule,
  required int bytes,
  bool eos = false,
}) =>
    _page(
      sequence: sequence,
      lacing: _lacingFor(bytes),
      body: Uint8List(bytes),
      granule: granule,
      eos: eos,
    );

Uint8List _vorbisIdentification(int sampleRate) {
  final packet = Uint8List(30);
  packet[0] = 1;
  packet.setRange(1, 7, ascii.encode('vorbis'));
  packet[11] = 2; // stereo
  ByteData.sublistView(packet).setUint32(12, sampleRate, Endian.little);
  return packet;
}

Uint8List _opusHead(int inputRate) {
  final packet = Uint8List(19);
  packet.setRange(0, 8, ascii.encode('OpusHead'));
  packet[8] = 1; // version
  packet[9] = 2; // stereo
  ByteData.sublistView(packet).setUint32(12, inputRate, Endian.little);
  return packet;
}

enum _Codec { vorbis, opus }

/// An Ogg file with a real identification packet, a comment packet carrying
/// [tags] and [artwork], megabytes of audio pages and a final page whose
/// granule position gives the duration.
Uint8List _oggFile(
  AudioTags tags, {
  _Codec codec = _Codec.vorbis,
  Uint8List? artwork,
  int sampleRate = 44100,
  int seconds = 120,
  int audio = 4 * 1024 * 1024,
}) {
  final body = VorbisTagWriter.commentBody(
    tags,
    artwork: artwork,
    artworkMime: artwork == null ? null : 'image/jpeg',
  );
  final ident =
      codec == _Codec.vorbis ? _vorbisIdentification(sampleRate) : _opusHead(sampleRate);
  final comment = (BytesBuilder(copy: false)
        ..add(codec == _Codec.vorbis
            ? const [3]
            : ascii.encode('OpusTags'))
        ..add(codec == _Codec.vorbis ? ascii.encode('vorbis') : const <int>[])
        ..add(body))
      .toBytes();

  final builder = BytesBuilder(copy: false);
  final identPages = _packetPages(ident, firstSequence: 0, bos: true);
  for (final page in identPages) {
    builder.add(page);
  }
  final commentPages = _packetPages(comment, firstSequence: identPages.length);
  for (final page in commentPages) {
    builder.add(page);
  }
  var sequence = identPages.length + commentPages.length;
  var written = 0;
  while (written < audio) {
    builder.add(_audioPage(sequence: sequence++, granule: written, bytes: 60000));
    written += 60000;
  }
  // Opus granules always tick at 48 kHz; the header's rate is the input rate.
  final granuleRate = codec == _Codec.opus ? 48000 : sampleRate;
  builder.add(_audioPage(
    sequence: sequence++,
    granule: granuleRate * seconds,
    bytes: 1000,
    eos: true,
  ));
  return builder.toBytes();
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sayuri-streamed-tags');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('a FLAC tag read skips padding and audio instead of loading them',
      () async {
    final artwork = Uint8List.fromList(List<int>.generate(4096, (i) => i % 251));
    final file = File('${temp.path}/big.flac')
      ..writeAsBytesSync(_flacFile(
        const AudioTags(title: 'Big', artist: 'Sayuri', album: 'Long'),
        artwork,
      ));
    expect(file.lengthSync(), greaterThan(6 * 1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.container, 'FLAC');
    expect(tags.title, 'Big');
    expect(tags.artist, 'Sayuri');
    expect(tags.artwork, artwork);

    // Headers plus the two metadata blocks that carry the tags; the 3 MB of
    // padding and 4 MB of audio are seeked over, not read.
    expect(TagIO.lastBytesRead, lessThan(16 * 1024));
  });

  test('an Ogg tag read touches only the headers and the last page', () async {
    final file = File('${temp.path}/big.ogg')
      ..writeAsBytesSync(_oggFile(
        const AudioTags(title: 'Ogg', artist: 'Sayuri'),
      ));
    expect(file.lengthSync(), greaterThan(4 * 1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.container, 'OGG Vorbis');
    expect(tags.title, 'Ogg');
    expect(tags.artist, 'Sayuri');
    expect(tags.duration, const Duration(seconds: 120));

    // Header packets plus the 128 KiB tail window, not the audio.
    expect(TagIO.lastBytesRead, lessThan(256 * 1024));
  });

  test('an Ogg comment packet larger than 8 MB keeps its tags', () async {
    // Base64 in the comment body makes this a ~12 MB packet spread over many
    // pages; stopping at an 8 MB budget would truncate it and drop the tags.
    final cover = Uint8List.fromList(
      List<int>.generate(9 * 1024 * 1024, (i) => i % 251),
    );
    final file = File('${temp.path}/cover.ogg')
      ..writeAsBytesSync(_oggFile(
        const AudioTags(title: 'Cover', artist: 'Sayuri', album: 'Artwork'),
        artwork: cover,
      ));
    expect(file.lengthSync(), greaterThan(12 * 1024 * 1024));

    final tags = TagIO.read(file);
    expect(tags.title, 'Cover');
    expect(tags.artist, 'Sayuri');
    expect(tags.album, 'Artwork');
    expect(tags.artwork, cover);
  });

  test('an Opus duration uses the fixed 48 kHz granule clock', () async {
    final file = File('${temp.path}/track.opus')
      ..writeAsBytesSync(_oggFile(
        const AudioTags(title: 'Opus', artist: 'Sayuri'),
        codec: _Codec.opus,
        sampleRate: 44100, // input rate; granules are still 48 kHz
        seconds: 90,
        audio: 1024 * 1024,
      ));

    final tags = TagIO.read(file);
    expect(tags.container, 'OGG Opus');
    expect(tags.title, 'Opus');
    expect(tags.duration, const Duration(seconds: 90));
  });
}
