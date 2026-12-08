import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'tag_io.dart';

/// Writes Vorbis comments into FLAC and Ogg containers without native code.
///
/// Both formats store tags as a Vorbis comment: a vendor string followed by
/// `KEY=value` entries. FLAC keeps it in metadata block 4; Ogg keeps it in the
/// second header packet. The audio payload is never re-encoded, and every
/// rebuilt Ogg page gets a fresh CRC, so players keep accepting the file.
class VorbisTagWriter {
  const VorbisTagWriter._();

  static const _vendor = 'Sayuri';

  /// The largest single disk read of the most recent [writeOgg].
  ///
  /// A diagnostic for tests: the writer streams pages, so this stays near one
  /// Ogg page (~65 KiB) however large the file is.
  static int lastLargestRead = 0;

  // ------------------------------------------------------------------ tags --

  /// The comment body shared by FLAC and Ogg: little-endian vendor length,
  /// vendor, entry count, then each `KEY=value` entry as utf-8.
  static Uint8List commentBody(
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final entries = <String, String>{};
    void put(String key, String? value) {
      final trimmed = value?.trim();
      if (trimmed != null && trimmed.isNotEmpty) entries[key] = trimmed;
    }

    put('TITLE', tags.title);
    put('ARTIST', tags.artist);
    put('ALBUMARTIST', tags.albumArtist);
    put('ALBUM', tags.album);
    put('GENRE', tags.genre);
    put('DATE', tags.year?.toString());
    put('TRACKNUMBER', tags.trackNumber?.toString());
    put('DISCNUMBER', tags.discNumber?.toString());
    put('COMPOSER', tags.composer);
    put('RELEASETYPE', tags.releaseType);
    put('REPLAYGAIN_TRACK_GAIN', _gainText(tags.replayGainTrack));
    put('REPLAYGAIN_ALBUM_GAIN', _gainText(tags.replayGainAlbum));
    put('LYRICS', tags.lyrics);
    if (artwork != null && artwork.isNotEmpty) {
      entries['METADATA_BLOCK_PICTURE'] = base64Encode(
        buildPictureBlock(artwork, artworkMime ?? 'image/jpeg'),
      );
    }

    final vendor = utf8.encode(_vendor);
    final items = entries.entries
        .map((entry) => utf8.encode('${entry.key}=${entry.value}'))
        .toList();
    final builder = BytesBuilder(copy: false);
    builder.add(_u32(vendor.length));
    builder.add(vendor);
    builder.add(_u32(items.length));
    for (final item in items) {
      builder.add(_u32(item.length));
      builder.add(item);
    }
    return builder.toBytes();
  }

  static String? _gainText(double? gain) {
    if (gain == null) return null;
    final rounded = gain.toStringAsFixed(2);
    return '${gain >= 0 ? '+' : ''}$rounded dB';
  }

  /// A FLAC PICTURE block body (front cover, type 3).
  ///
  /// Unlike Vorbis comment lengths, every integer in a FLAC picture is
  /// big-endian; the reader (and every other FLAC implementation) expects that.
  static Uint8List buildPictureBlock(Uint8List artwork, String mime) {
    final mimeBytes = ascii.encode(mime);
    final builder = BytesBuilder(copy: false);
    builder.add(_u32be(3)); // picture type: front cover
    builder.add(_u32be(mimeBytes.length));
    builder.add(mimeBytes);
    builder.add(_u32be(0)); // description
    builder.add(_u32be(0)); // width
    builder.add(_u32be(0)); // height
    builder.add(_u32be(0)); // colour depth
    builder.add(_u32be(0)); // palette colours
    builder.add(_u32be(artwork.length));
    builder.add(artwork);
    return builder.toBytes();
  }

  static Uint8List _u32(int value) {
    final bytes = ByteData(4)..setUint32(0, value, Endian.little);
    return bytes.buffer.asUint8List();
  }

  static Uint8List _u32be(int value) {
    final bytes = ByteData(4)..setUint32(0, value, Endian.big);
    return bytes.buffer.asUint8List();
  }

  // ------------------------------------------------------------------ FLAC --

  /// Rewrites [file]'s VORBIS_COMMENT block (and PICTURE when [artwork] is
  /// given), copying the audio frames untouched.
  static void writeFlac(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final blocks = <(int, Uint8List)>[];
    final length = raf.lengthSync();
    final magic = raf.readSync(4);
    if (String.fromCharCodes(magic) != 'fLaC') {
      raf.closeSync();
      throw TagWriteException('Not a FLAC file: ${file.path}');
    }

    var offset = 4;
    var replacedComments = false;
    var replacedPicture = false;
    var last = false;
    while (!last && offset + 4 <= length) {
      raf.setPositionSync(offset);
      final header = raf.readSync(4);
      last = (header[0] & 0x80) != 0;
      final type = header[0] & 0x7F;
      final size = (header[1] << 16) | (header[2] << 8) | header[3];
      offset += 4;
      if (offset + size > length) {
        raf.closeSync();
        throw TagWriteException('FLAC metadata is truncated: ${file.path}');
      }
      final body = raf.readSync(size);
      offset += size;
      if (type == 127) continue; // invalid block type: drop it.
      if (type == 4) {
        if (replacedComments) continue;
        replacedComments = true;
        blocks.add((
          4,
          commentBody(tags, artwork: artwork, artworkMime: artworkMime),
        ));
        continue;
      }
      if (type == 6 && artwork != null && artworkMime != null) {
        if (replacedPicture) continue;
        replacedPicture = true;
        blocks.add((6, buildPictureBlock(artwork, artworkMime)));
        continue;
      }
      blocks.add((type, body));
    }
    if (blocks.isEmpty || blocks.first.$1 != 0) {
      raf.closeSync();
      throw TagWriteException(
        'FLAC file has no STREAMINFO block: ${file.path}',
      );
    }
    if (!replacedComments) {
      blocks.add((
        4,
        commentBody(tags, artwork: artwork, artworkMime: artworkMime),
      ));
    }
    if (artwork != null && artworkMime != null && !replacedPicture) {
      blocks.add((6, buildPictureBlock(artwork, artworkMime)));
    }

    final temp = _tempFor(file);
    final out = temp.openSync(mode: FileMode.write);
    try {
      out.writeFromSync(ascii.encode('fLaC'));
      for (var i = 0; i < blocks.length; i++) {
        final (type, body) = blocks[i];
        final header = Uint8List(4);
        header[0] = (i == blocks.length - 1 ? 0x80 : 0x00) | (type & 0x7F);
        header[1] = (body.length >> 16) & 0xFF;
        header[2] = (body.length >> 8) & 0xFF;
        header[3] = body.length & 0xFF;
        out.writeFromSync(header);
        out.writeFromSync(body);
      }
      _copyFrom(raf, out, offset, length);
    } finally {
      raf.closeSync();
      out.closeSync();
    }
    temp.renameSync(file.path);
  }

  // ------------------------------------------------------------------- Ogg --

  /// Rewrites the Vorbis comment (or OpusTags) header packet in [file].
  ///
  /// Header pages for the audio stream are rebuilt with fresh CRCs; audio pages
  /// are copied byte-for-byte, only their page sequence numbers are shifted if
  /// the rebuilt header needs a different number of pages.
  static void writeOgg(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final temp = _tempFor(file);
    final out = temp.openSync(mode: FileMode.write);
    var complete = false;
    try {
      final length = raf.lengthSync();
      if (length <= 0 || length > 512 * 1024 * 1024) {
        throw TagWriteException('Ogg file is too large to retag: ${file.path}');
      }
      lastLargestRead = 0;

      // First pass: the header packets, read page by page. Only the pages that
      // carry the comments are held, so a multi-hundred-megabyte file costs a
      // few kilobytes here instead of a full-file copy.
      final packets = <Uint8List>[];
      var buffer = BytesBuilder(copy: false);
      int? serial;
      var firstSequence = 0;
      var wantedPackets = 0;
      var isVorbis = false;
      var consumedPages = 0;
      var trailingLacing = const <int>[];
      Uint8List? trailingBytes;
      var lastGranule = 0;
      int? lastConsumedSequence;

      var offset = 0;
      while (offset < length) {
        final page = _readPage(raf, offset, length);
        if (page == null) {
          if (offset == 0) {
            throw TagWriteException('Not an Ogg file: ${file.path}');
          }
          break;
        }
        offset += page.length;
        if (serial == null) {
          // Identify the audio stream from its first page.
          serial = page.serial;
          firstSequence = page.sequence;
          final opusFirst = _startsWith(page.body, ascii.encode('OpusHead'));
          isVorbis = page.body.length > 7 &&
              page.body[0] == 1 &&
              _startsWith(
                Uint8List.sublistView(page.body, 1),
                ascii.encode('vorbis'),
              );
          if (!opusFirst && !isVorbis) {
            throw TagWriteException(
              'Unsupported Ogg stream: ${file.path}. Sayuri writes Vorbis and '
              'Opus comments only.',
            );
          }
          wantedPackets = isVorbis ? 3 : 2;
        }
        if (page.serial != serial) continue;
        var cursor = 0;
        for (var i = 0; i < page.lacing.length; i++) {
          final lace = page.lacing[i];
          buffer.add(Uint8List.sublistView(page.body, cursor, cursor + lace));
          cursor += lace;
          if (lace < 255) {
            packets.add(buffer.toBytes());
            buffer = BytesBuilder(copy: false);
            if (packets.length == wantedPackets) {
              trailingLacing = page.lacing.sublist(i + 1);
              trailingBytes = Uint8List.sublistView(page.body, cursor);
              lastGranule = page.granule;
              lastConsumedSequence = page.sequence;
              break;
            }
          }
        }
        consumedPages++;
        if (packets.length == wantedPackets) break;
      }
      if (serial == null || packets.length < wantedPackets) {
        throw TagWriteException('Ogg header packets are incomplete: ${file.path}');
      }

      final comment = commentBody(
        tags,
        artwork: artwork,
        artworkMime: artworkMime,
      );
      final newComment = isVorbis
          ? (BytesBuilder()
                ..add(const [3])
                ..add(ascii.encode('vorbis'))
                ..add(comment)
                ..add(const [1]))
              .toBytes()
          : (BytesBuilder()
                ..add(ascii.encode('OpusTags'))
                ..add(comment))
              .toBytes();

      final rebuilt = _buildHeaderPages(
        serial: serial,
        firstSequence: firstSequence,
        packets: <Uint8List>[
          packets[0],
          newComment,
          if (isVorbis) packets[2],
        ],
        separatePackets: !isVorbis,
        trailingLacing: trailingLacing,
        trailingBytes: trailingBytes,
        trailingGranule: lastGranule,
      );

      // Second pass: stream the pages out. The consumed header pages are
      // replaced by the rebuilt ones, and audio pages are copied one at a time,
      // their sequence numbers shifted only if the header page count changed.
      final delta = rebuilt.length - consumedPages;
      var sawHeaderEnd = false;
      offset = 0;
      while (offset < length) {
        final page = _readPage(raf, offset, length);
        if (page == null) {
          // Trailing bytes that are not an Ogg page: copy them through so a
          // rewrite never truncates the file.
          _copyRest(raf, out, offset, length);
          break;
        }
        offset += page.length;
        if (page.serial != serial) {
          out.writeFromSync(page.bytes);
          continue;
        }
        if (!sawHeaderEnd) {
          if (page.sequence == lastConsumedSequence) {
            sawHeaderEnd = true;
            for (final rebuiltPage in rebuilt) {
              out.writeFromSync(rebuiltPage);
            }
            if (delta == 0) {
              // The rebuilt header occupies exactly the pages it replaced, so
              // every page after it is byte-identical: copy the rest straight
              // through instead of parsing pages that will not change.
              _copyRest(raf, out, offset, length);
              offset = length;
              break;
            }
          }
          continue;
        }
        // The header grew or shrank: renumber this page and recompute its CRC.
        // The page buffer belongs to the writer, so patch it in place rather
        // than copying it a second time.
        _writeU32(page.bytes, 18, page.sequence + delta);
        _writeU32(page.bytes, 22, _crc32(page.bytes));
        out.writeFromSync(page.bytes);
      }
      if (!sawHeaderEnd) {
        throw TagWriteException('Could not rebuild the Ogg header pages.');
      }
      out.closeSync();
      complete = true;
      temp.renameSync(file.path);
    } finally {
      raf.closeSync();
      if (!complete) {
        try {
          out.closeSync();
        } catch (_) {
          // Already closed by the write path.
        }
        if (temp.existsSync()) temp.deleteSync();
      }
    }
  }

  /// Copies the bytes in `[start, end)` from [raf] to [out], in bounded chunks.
  ///
  /// Used for the untouched tail of a rewrite and for trailing bytes that are
  /// not a whole Ogg page, so memory stays flat however big the file is.
  static void _copyRest(
    RandomAccessFile raf,
    RandomAccessFile out,
    int start,
    int end,
  ) {
    const chunk = 1024 * 1024;
    var position = start;
    while (position < end) {
      raf.setPositionSync(position);
      final size = (end - position) < chunk ? end - position : chunk;
      final bytes = raf.readSync(size);
      _noteRead(bytes.length);
      if (bytes.isEmpty) break;
      out.writeFromSync(bytes);
      position += bytes.length;
    }
  }

  static List<Uint8List> _buildHeaderPages({
    required int serial,
    required int firstSequence,
    required List<Uint8List> packets,
    required bool separatePackets,
    required List<int> trailingLacing,
    Uint8List? trailingBytes,
    required int trailingGranule,
  }) {
    final pages = <Uint8List>[];
    var sequence = firstSequence;
    var segments = <int>[];
    var data = BytesBuilder(copy: false);
    var continued = false;
    var beginning = true;

    Uint8List flush({int granule = 0}) {
      final page = _encodePage(
        serial: serial,
        sequence: sequence++,
        continued: continued,
        beginningOfStream: beginning,
        granule: granule,
        lacing: List<int>.of(segments),
        body: data.toBytes(),
      );
      beginning = false;
      segments = <int>[];
      data = BytesBuilder(copy: false);
      continued = false;
      return page;
    }

    void addLace(int lace, Uint8List source, int start) {
      if (segments.length == 255) {
        final page = flush();
        pages.add(page);
        continued = true;
      }
      segments.add(lace);
      data.add(Uint8List.sublistView(source, start, start + lace));
    }

    for (var index = 0; index < packets.length; index++) {
      final packet = packets[index];
      final lacing = _lacingFor(packet.length);
      var consumed = 0;
      for (final lace in lacing) {
        addLace(lace, packet, consumed);
        consumed += lace;
      }
      // The identification header must live on its own first page, and Opus
      // requires the comment header page to stay separate from audio too.
      if (index == 0 || separatePackets) pages.add(flush());
    }
    if (trailingBytes != null && trailingLacing.isNotEmpty) {
      var consumed = 0;
      for (final lace in trailingLacing) {
        addLace(lace, trailingBytes, consumed);
        consumed += lace;
      }
      pages.add(flush(granule: trailingGranule));
      return pages;
    }
    if (segments.isNotEmpty) pages.add(flush());
    return pages;
  }

  static List<int> _lacingFor(int bytes) {
    final lacing = <int>[];
    var remaining = bytes;
    while (remaining >= 255) {
      lacing.add(255);
      remaining -= 255;
    }
    lacing.add(remaining);
    return lacing;
  }

  static Uint8List _encodePage({
    required int serial,
    required int sequence,
    required bool continued,
    required bool beginningOfStream,
    required int granule,
    required List<int> lacing,
    required Uint8List body,
  }) {
    final page = Uint8List(27 + lacing.length + body.length);
    page[0] = 0x4F;
    page[1] = 0x67;
    page[2] = 0x67;
    page[3] = 0x53;
    page[4] = 0; // stream structure version
    page[5] = (continued ? 0x01 : 0x00) | (beginningOfStream ? 0x02 : 0x00);
    final granuleData = ByteData(8)..setUint64(0, granule, Endian.little);
    page.setRange(6, 14, granuleData.buffer.asUint8List());
    _writeU32(page, 14, serial);
    _writeU32(page, 18, sequence);
    _writeU32(page, 22, 0);
    page[26] = lacing.length;
    page.setRange(27, 27 + lacing.length, lacing);
    page.setRange(27 + lacing.length, page.length, body);
    _writeU32(page, 22, _crc32(page));
    return page;
  }

  /// Reads the single Ogg page that starts at [offset], or null when the bytes
  /// there are not a complete page.
  ///
  /// An Ogg page is at most 27 + 255 + 255 * 255 = 65,307 bytes, which is what
  /// lets the writer stream a multi-hundred-megabyte file.
  static _OggPageData? _readPage(
    RandomAccessFile raf,
    int offset,
    int length,
  ) {
    if (offset + 27 > length) return null;
    raf.setPositionSync(offset);
    final header = raf.readSync(27);
    _noteRead(header.length);
    if (header.length < 27) return null;
    if (!(header[0] == 0x4F &&
        header[1] == 0x67 &&
        header[2] == 0x67 &&
        header[3] == 0x53)) {
      return null;
    }
    final segmentCount = header[26];
    final lacing = segmentCount == 0 ? Uint8List(0) : raf.readSync(segmentCount);
    _noteRead(lacing.length);
    if (lacing.length < segmentCount) return null;
    var bodyLength = 0;
    for (final lace in lacing) {
      bodyLength += lace;
    }
    final body = bodyLength == 0 ? Uint8List(0) : raf.readSync(bodyLength);
    _noteRead(body.length);
    if (body.length < bodyLength) return null;
    final pageLength = 27 + segmentCount + bodyLength;
    final bytes = Uint8List(pageLength)
      ..setRange(0, 27, header)
      ..setRange(27, 27 + segmentCount, lacing)
      ..setRange(27 + segmentCount, pageLength, body);
    return _OggPageData(
      length: pageLength,
      serial: _readU32(bytes, 14),
      sequence: _readU32(bytes, 18),
      granule: ByteData.sublistView(bytes, 6, 14).getUint64(0, Endian.little),
      lacing: lacing,
      body: body,
      bytes: bytes,
    );
  }

  static void _noteRead(int bytes) {
    if (bytes > lastLargestRead) lastLargestRead = bytes;
  }

  // ------------------------------------------------------------------ io ---

  static File _tempFor(File file) {
    final temp = File('${file.path}.sayuri.tmp');
    if (temp.existsSync()) temp.deleteSync();
    return temp;
  }

  static void _copyFrom(
    RandomAccessFile source,
    RandomAccessFile out,
    int start,
    int end,
  ) {
    const chunk = 4 * 1024 * 1024;
    var position = start;
    while (position < end) {
      source.setPositionSync(position);
      final size = (end - position) < chunk ? end - position : chunk;
      out.writeFromSync(source.readSync(size));
      position += size;
    }
  }

  static int _readU32(Uint8List bytes, int offset) =>
      bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);

  static void _writeU32(Uint8List bytes, int offset, int value) {
    bytes[offset] = value & 0xFF;
    bytes[offset + 1] = (value >> 8) & 0xFF;
    bytes[offset + 2] = (value >> 16) & 0xFF;
    bytes[offset + 3] = (value >> 24) & 0xFF;
  }

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static final Uint32List _crcTable = _buildCrcTable();

  static Uint32List _buildCrcTable() {
    final table = Uint32List(256);
    for (var i = 0; i < 256; i++) {
      var value = i << 24;
      for (var bit = 0; bit < 8; bit++) {
        value = (value & 0x80000000) != 0
            ? ((value << 1) ^ 0x04C11DB7) & 0xFFFFFFFF
            : (value << 1) & 0xFFFFFFFF;
      }
      table[i] = value;
    }
    return table;
  }

  /// The Ogg CRC-32: polynomial 0x04C11DB7, no reflection, no final xor.
  static int _crc32(Uint8List bytes) {
    var crc = 0;
    for (final byte in bytes) {
      crc = ((crc << 8) & 0xFFFFFFFF) ^ _crcTable[((crc >> 24) & 0xFF) ^ byte];
    }
    return crc;
  }
}

class _OggPageData {
  const _OggPageData({
    required this.length,
    required this.serial,
    required this.sequence,
    required this.granule,
    required this.lacing,
    required this.body,
    required this.bytes,
  });

  /// Length of the page in the file, header included.
  final int length;
  final int serial;
  final int sequence;
  final int granule;
  final List<int> lacing;

  /// The page payload, without the 27-byte header and segment table.
  final Uint8List body;

  /// The whole page, header and segment table included, for copying or CRC
  /// patching without reading it again.
  final Uint8List bytes;
}
