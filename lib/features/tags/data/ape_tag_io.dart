import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'tag_io.dart';

/// Reads and writes APEv2 tags used by Monkey's Audio (`.ape`), WavPack
/// (`.wv`), and True Audio (`.tta`).
class ApeTagIO {
  const ApeTagIO._();

  static const _preamble = 'APETAGEX';
  static const _footerSize = 32;
  static const _id3v1Size = 128;

  static const int _flagContainsHeader = 0x80000000;
  static const int _flagContainsFooter = 0x40000000;
  static const int _flagIsHeader = 0x20000000;
  static const int _flagItemBinary = 1 << 1;

  /// Reads an APEv2 tag from the end of [raf] (before any trailing ID3v1 tag).
  /// Returns `null` if no APEv2 footer is found.
  static AudioTags? read(
    RandomAccessFile raf,
    int length, {
    String container = 'APE',
  }) {
    final loc = _locateFooter(raf, length);
    if (loc == null) return null;

    final footerOffset = loc.footerOffset;
    final itemsStart = loc.itemsStart;
    final itemCount = loc.itemCount;
    final itemsLength = footerOffset - itemsStart;
    if (itemsLength < 0 || itemsLength > 32 * 1024 * 1024) return null;

    raf.setPositionSync(itemsStart);
    final payload = raf.readSync(itemsLength);

    String? title;
    String? artist;
    String? albumArtist;
    String? album;
    String? genre;
    int? year;
    int? trackNumber;
    int? discNumber;
    double? replayGainTrack;
    double? replayGainAlbum;
    String? lyrics;
    Uint8List? artwork;
    String? artworkMime;

    var pos = 0;
    for (var i = 0; i < itemCount && pos + 8 <= payload.length; i++) {
      final valueSize = _uint32LE(payload, pos);
      final itemFlags = _uint32LE(payload, pos + 4);
      pos += 8;

      final keyEnd = payload.indexOf(0, pos);
      if (keyEnd < 0) break;
      final key = latin1.decode(payload.sublist(pos, keyEnd)).trim().toLowerCase();
      pos = keyEnd + 1;

      if (valueSize < 0 || pos + valueSize > payload.length) break;
      final valueBytes = payload.sublist(pos, pos + valueSize);
      pos += valueSize;

      final itemType = (itemFlags >> 1) & 0x3;
      if (itemType == 1 || key.startsWith('cover art')) {
        // Binary item: "<description>\0<imageBytes>".
        final sep = valueBytes.indexOf(0);
        if (sep >= 0 && sep + 1 < valueBytes.length && artwork == null) {
          final image = Uint8List.fromList(valueBytes.sublist(sep + 1));
          artwork = image;
          artworkMime = _sniffImageMime(image);
        }
        continue;
      }

      if (itemType != 0) continue; // Skip external locators.
      final text = _decodeUtf8List(valueBytes);
      if (text == null || text.isEmpty) continue;

      switch (key) {
        case 'title':
          title ??= text;
        case 'artist':
          artist ??= text;
        case 'album artist':
        case 'albumartist':
          albumArtist ??= text;
        case 'album':
          album ??= text;
        case 'genre':
          genre ??= text;
        case 'year':
        case 'date':
          year ??= _parseYear(text);
        case 'track':
          trackNumber ??= _parseLeadingInt(text);
        case 'disc':
        case 'discnumber':
          discNumber ??= _parseLeadingInt(text);
        case 'lyrics':
        case 'unsyncedlyrics':
          lyrics ??= text;
        case 'replaygain_track_gain':
          replayGainTrack ??= _parseGain(text);
        case 'replaygain_album_gain':
          replayGainAlbum ??= _parseGain(text);
      }
    }

    return AudioTags(
      title: title,
      artist: artist,
      albumArtist: albumArtist,
      album: album,
      genre: genre,
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      replayGainTrack: replayGainTrack,
      replayGainAlbum: replayGainAlbum,
      lyrics: lyrics,
      artwork: artwork,
      artworkMime: artworkMime,
      container: container,
    );
  }

  /// Writes an APEv2 tag at the end of [file], replacing any existing trailing
  /// APEv2 and/or ID3v1 tag while leaving the audio payload untouched.
  static void write(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final int length;
    int audioEnd;
    try {
      length = raf.lengthSync();
      audioEnd = length;

      // Check for trailing ID3v1.
      if (length >= _id3v1Size) {
        raf.setPositionSync(length - _id3v1Size);
        final v1 = raf.readSync(3);
        if (String.fromCharCodes(v1) == 'TAG') {
          audioEnd = length - _id3v1Size;
        }
      }

      // Check for APEv2 footer at end of audio (or before ID3v1).
      final loc = _locateFooter(raf, length);
      if (loc != null && loc.tagStart < audioEnd) {
        audioEnd = loc.tagStart;
      }
    } finally {
      raf.closeSync();
    }

    final items = BytesBuilder(copy: false);
    var itemCount = 0;

    void addText(String key, String? value) {
      if (value == null || value.isEmpty) return;
      final valBytes = utf8.encode(value);
      items.add(_uint32LEBytes(valBytes.length));
      items.add(_uint32LEBytes(0)); // UTF-8 text item
      items.add(ascii.encode(key));
      items.addByte(0);
      items.add(valBytes);
      itemCount++;
    }

    addText('Title', tags.title);
    addText('Artist', tags.artist);
    addText('Album Artist', tags.albumArtist);
    addText('Album', tags.album);
    addText('Genre', tags.genre);
    if (tags.year != null) addText('Year', tags.year.toString());
    if (tags.trackNumber != null) addText('Track', tags.trackNumber.toString());
    if (tags.discNumber != null) addText('Disc', tags.discNumber.toString());
    if (tags.replayGainTrack != null) {
      addText('REPLAYGAIN_TRACK_GAIN', '${tags.replayGainTrack} dB');
    }
    if (tags.replayGainAlbum != null) {
      addText('REPLAYGAIN_ALBUM_GAIN', '${tags.replayGainAlbum} dB');
    }
    if (tags.lyrics != null && tags.lyrics!.trim().isNotEmpty) {
      addText('Lyrics', tags.lyrics);
    }
    if (artwork != null && artwork.isNotEmpty) {
      final ext = (artworkMime ?? '').contains('png') ? 'png' : 'jpg';
      final desc = ascii.encode('cover.$ext');
      final valLen = desc.length + 1 + artwork.length;
      items.add(_uint32LEBytes(valLen));
      items.add(_uint32LEBytes(_flagItemBinary));
      items.add(ascii.encode('Cover Art (Front)'));
      items.addByte(0);
      items.add(desc);
      items.addByte(0);
      items.add(artwork);
      itemCount++;
    }

    final itemsBytes = items.takeBytes();
    final tagSize = itemsBytes.length + _footerSize;
    final header = _buildHeaderFooter(
      tagSize: tagSize,
      itemCount: itemCount,
      isHeader: true,
    );
    final footer = _buildHeaderFooter(
      tagSize: tagSize,
      itemCount: itemCount,
      isHeader: false,
    );

    final out = file.openSync(mode: FileMode.writeOnlyAppend);
    try {
      out.truncateSync(audioEnd);
      out.setPositionSync(audioEnd);
      out.writeFromSync(header);
      out.writeFromSync(itemsBytes);
      out.writeFromSync(footer);
    } finally {
      out.closeSync();
    }
  }

  static Uint8List _buildHeaderFooter({
    required int tagSize,
    required int itemCount,
    required bool isHeader,
  }) {
    final flags = _flagContainsHeader |
        _flagContainsFooter |
        (isHeader ? _flagIsHeader : 0);
    final out = Uint8List(_footerSize);
    out.setAll(0, ascii.encode(_preamble));
    _writeUint32LE(out, 8, 2000); // APEv2
    _writeUint32LE(out, 12, tagSize);
    _writeUint32LE(out, 16, itemCount);
    _writeUint32LE(out, 20, flags);
    return out;
  }

  static _ApeLocation? _locateFooter(RandomAccessFile raf, int length) {
    final candidates = <int>[
      if (length >= _footerSize) length - _footerSize,
      if (length >= _id3v1Size + _footerSize) length - _id3v1Size - _footerSize,
    ];
    for (final footerOffset in candidates) {
      raf.setPositionSync(footerOffset);
      final footer = raf.readSync(_footerSize);
      if (footer.length < _footerSize) continue;
      if (String.fromCharCodes(footer.take(8)) != _preamble) continue;
      final version = _uint32LE(footer, 8);
      if (version != 2000 && version != 1000) continue;
      final tagSize = _uint32LE(footer, 12);
      final itemCount = _uint32LE(footer, 16);
      final flags = _uint32LE(footer, 20);
      if ((flags & _flagIsHeader) != 0) continue;
      if (tagSize < _footerSize) continue;
      final itemsStart = footerOffset - (tagSize - _footerSize);
      if (itemsStart < 0) continue;
      final hasHeader = (flags & _flagContainsHeader) != 0;
      final tagStart = hasHeader && itemsStart >= _footerSize
          ? itemsStart - _footerSize
          : itemsStart;
      return _ApeLocation(
        tagStart: tagStart,
        itemsStart: itemsStart,
        footerOffset: footerOffset,
        itemCount: itemCount,
      );
    }
    return null;
  }

  static String? _decodeUtf8List(List<int> bytes) {
    final raw = utf8.decode(bytes, allowMalformed: true);
    final parts = raw
        .split('\u0000')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (parts.isEmpty) return null;
    return parts.join(' / ');
  }

  static int? _parseYear(String text) {
    final match = RegExp(r'(\d{4})').firstMatch(text);
    return match == null ? null : int.tryParse(match.group(1)!);
  }

  static int? _parseLeadingInt(String text) {
    final part = text.split('/').first.trim();
    return int.tryParse(part);
  }

  static double? _parseGain(String text) {
    final match = RegExp(r'[-+]?\d+(?:\.\d+)?').firstMatch(text);
    return match == null ? null : double.tryParse(match.group(0)!);
  }

  static String _sniffImageMime(Uint8List bytes) {
    if (bytes.length >= 4 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return 'image/png';
    }
    return 'image/jpeg';
  }

  static int _uint32LE(Uint8List b, int o) =>
      b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);

  static Uint8List _uint32LEBytes(int v) => Uint8List(4)
    ..[0] = v & 0xFF
    ..[1] = (v >> 8) & 0xFF
    ..[2] = (v >> 16) & 0xFF
    ..[3] = (v >> 24) & 0xFF;

  static void _writeUint32LE(Uint8List b, int o, int v) {
    b[o] = v & 0xFF;
    b[o + 1] = (v >> 8) & 0xFF;
    b[o + 2] = (v >> 16) & 0xFF;
    b[o + 3] = (v >> 24) & 0xFF;
  }
}

class _ApeLocation {
  const _ApeLocation({
    required this.tagStart,
    required this.itemsStart,
    required this.footerOffset,
    required this.itemCount,
  });

  final int tagStart;
  final int itemsStart;
  final int footerOffset;
  final int itemCount;
}
