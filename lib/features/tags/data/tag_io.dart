import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../lyrics/data/lrc.dart';
import 'mp4_tag_io.dart';
import 'vorbis_tag_writer.dart';

/// Embedded metadata read from an audio file.
class AudioTags {
  const AudioTags({
    this.title,
    this.artist,
    this.albumArtist,
    this.album,
    this.genre,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.replayGainTrack,
    this.replayGainAlbum,
    this.duration,
    this.bitrate,
    this.sampleRate,
    this.channels,
    this.artwork,
    this.artworkMime,
    this.lyrics,
    this.container,
  });

  final String? title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final double? replayGainTrack;
  final double? replayGainAlbum;
  final Duration? duration;
  final int? bitrate;
  final int? sampleRate;
  final int? channels;
  final Uint8List? artwork;
  final String? artworkMime;
  final String? lyrics;
  final String? container;

  bool get isEmpty => title == null && artist == null && album == null;

  AudioTags copyWith({
    String? title,
    String? artist,
    String? albumArtist,
    String? album,
    String? genre,
    int? year,
    int? trackNumber,
    int? discNumber,
    double? replayGainTrack,
    double? replayGainAlbum,
    String? lyrics,
  }) =>
      AudioTags(
        title: title ?? this.title,
        artist: artist ?? this.artist,
        albumArtist: albumArtist ?? this.albumArtist,
        album: album ?? this.album,
        genre: genre ?? this.genre,
        year: year ?? this.year,
        trackNumber: trackNumber ?? this.trackNumber,
        discNumber: discNumber ?? this.discNumber,
        replayGainTrack: replayGainTrack ?? this.replayGainTrack,
        replayGainAlbum: replayGainAlbum ?? this.replayGainAlbum,
        duration: duration,
        bitrate: bitrate,
        sampleRate: sampleRate,
        channels: channels,
        artwork: artwork,
        artworkMime: artworkMime,
        lyrics: lyrics ?? this.lyrics,
        container: container,
      );

  Map<String, Object?> toJson() => {
        'title': title,
        'artist': artist,
        'albumArtist': albumArtist,
        'album': album,
        'genre': genre,
        'year': year,
        'trackNumber': trackNumber,
        'discNumber': discNumber,
        'replayGainTrack': replayGainTrack,
        'replayGainAlbum': replayGainAlbum,
        'durationMs': duration?.inMilliseconds,
        'bitrate': bitrate,
        'sampleRate': sampleRate,
        'channels': channels,
      };
}

/// Raised when a file's container has no writable tag layout.
class TagWriteException implements Exception {
  TagWriteException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Reads and writes embedded tags without a native dependency.
class TagIO {
  const TagIO._();

  static const int _id3v1Size = 128;

  // ---------------------------------------------------------------- read --

  static AudioTags read(File file) {
    final raf = file.openSync();
    try {
      final length = raf.lengthSync();
      if (length == 0) return const AudioTags();
      final head = raf.readSync(16);
      final signature = String.fromCharCodes(head.take(4));
      if (signature == 'fLaC') {
        return _readFlac(raf, length);
      }
      if (signature == 'OggS') {
        return _readOgg(raf, length);
      }
      if (head.length >= 8 && String.fromCharCodes(head.skip(4).take(4)) == 'ftyp') {
        return Mp4TagIO.read(raf, length);
      }
      if (String.fromCharCodes(head.take(3)) == 'ID3') {
        final tags = _readId3v2(raf, length);
        return _withId3v1Fallback(raf, length, tags);
      }
      // RIFF/WAVE may embed an ID3 chunk.
      if (String.fromCharCodes(head.take(4)) == 'RIFF') {
        final tags = _readRiffId3(raf, length);
        if (tags != null) return tags;
      }
      final v1 = _readId3v1(raf, length);
      return v1 ?? const AudioTags(container: 'unknown');
    } finally {
      raf.closeSync();
    }
  }

  static AudioTags _withId3v1Fallback(
    RandomAccessFile raf,
    int length,
    AudioTags tags,
  ) {
    if (!tags.isEmpty) return tags;
    return _readId3v1(raf, length) ?? tags;
  }

  static AudioTags? _readId3v1(RandomAccessFile raf, int length) {
    if (length < _id3v1Size) return null;
    raf.setPositionSync(length - _id3v1Size);
    final bytes = raf.readSync(_id3v1Size);
    if (String.fromCharCodes(bytes.take(3)) != 'TAG') return null;
    String field(int offset, int size) {
      final raw = bytes.sublist(offset, offset + size);
      final end = raw.indexOf(0);
      return latin1.decode(end < 0 ? raw : raw.sublist(0, end)).trim();
    }

    // ID3v1.1 stores the track number in the last comment byte when the
    // preceding byte is zero.
    final trackNumber = bytes[125] == 0 && bytes[126] != 0 ? bytes[126] : null;
    return AudioTags(
      title: _nullIfEmpty(field(3, 30)),
      artist: _nullIfEmpty(field(33, 30)),
      album: _nullIfEmpty(field(63, 30)),
      year: int.tryParse(field(93, 4)),
      trackNumber: trackNumber,
      container: 'ID3v1',
    );
  }

  static AudioTags _readId3v2(RandomAccessFile raf, int length) {
    raf.setPositionSync(0);
    final header = raf.readSync(10);
    final major = header[3];
    final flags = header[5];
    final tagSize = _syncsafe(header, 6);
    final total = tagSize + 10 + ((flags & 0x10) != 0 ? 10 : 0);
    final available = total.clamp(0, length);
    raf.setPositionSync(0);
    final bytes = raf.readSync(available);
    return _parseId3v2(bytes, major);
  }

  static final RegExp _bracketGenre = RegExp(r'\((\d{1,3})\)');

  static AudioTags _parseId3v2(Uint8List bytes, int major) {
    var offset = 10;
    if (bytes.length < 10) return const AudioTags(container: 'ID3');
    final flags = bytes[5];
    if ((flags & 0x40) != 0) {
      // Extended header: skip its size field.
      final extSize = major >= 4 ? _syncsafe(bytes, offset) : _uint32(bytes, offset) + 4;
      offset += extSize;
    }
    String? title, artist, albumArtist, album, genre, yearText, trackText, discText;
    String? usltLyrics, syltLyrics;
    double? rgTrack, rgAlbum;
    Uint8List? artwork;
    String? artworkMime;
    final end = bytes.length;
    while (offset + 10 <= end) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      if (!RegExp(r'^[A-Z0-9]{4}$').hasMatch(id)) break;
      final size = major >= 4 ? _syncsafe(bytes, offset + 4) : _uint32(bytes, offset + 4);
      if (size <= 0 || offset + 10 + size > end) break;
      final frame = bytes.sublist(offset + 10, offset + 10 + size);
      switch (id) {
        case 'TIT2':
          title = _decodeTextFrame(frame);
        case 'TPE1':
          artist = _decodeTextFrame(frame);
        case 'TPE2':
          albumArtist = _decodeTextFrame(frame);
        case 'TALB':
          album = _decodeTextFrame(frame);
        case 'TCON':
          genre = _cleanGenre(_decodeTextFrame(frame));
        case 'TDRC':
        case 'TYER':
          yearText = _decodeTextFrame(frame);
        case 'TRCK':
          trackText = _decodeTextFrame(frame);
        case 'TPOS':
          discText = _decodeTextFrame(frame);
        case 'USLT':
          usltLyrics ??= _decodeUsltFrame(frame);
        case 'SYLT':
          syltLyrics ??= _decodeSyltFrame(frame);
        case 'TXXX':
          final txxx = _decodeUserTextFrame(frame);
          if (txxx != null) {
            final key = txxx.$1.toUpperCase().replaceAll('_', '');
            final value = _gainFromText(txxx.$2);
            if (key == 'REPLAYGAINTRACKGAIN') rgTrack = value;
            if (key == 'REPLAYGAINALBUMGAIN') rgAlbum = value;
          }
        case 'APIC':
          final parsed = _decodeApicFrame(frame);
          if (parsed != null && artwork == null) {
            artwork = parsed.$2;
            artworkMime = parsed.$1;
          }
        default:
          break;
      }
      offset += 10 + size;
    }
    return AudioTags(
      title: _nullIfEmpty(title),
      artist: _nullIfEmpty(artist),
      albumArtist: _nullIfEmpty(albumArtist),
      album: _nullIfEmpty(album),
      genre: _nullIfEmpty(genre),
      year: _yearFrom(yearText),
      trackNumber: _trackFrom(trackText),
      discNumber: _trackFrom(discText),
      replayGainTrack: rgTrack,
      replayGainAlbum: rgAlbum,
      artwork: artwork,
      artworkMime: artworkMime,
      lyrics: _nullIfEmpty(syltLyrics ?? usltLyrics),
      container: 'ID3v2.$major',
    );
  }

  static AudioTags? _readRiffId3(RandomAccessFile raf, int length) {
    raf.setPositionSync(0);
    final bytes = raf.readSync(length.clamp(0, 8 * 1024 * 1024));
    final marker = _indexOfAscii(bytes, 'ID3');
    if (marker < 0) return null;
    final sub = Uint8List.sublistView(bytes, marker);
    return _parseId3v2(sub, sub.length > 3 ? sub[3] : 3);
  }

  static AudioTags _readFlac(RandomAccessFile raf, int length) {
    raf.setPositionSync(0);
    final bytes = raf.readSync(length.clamp(0, 64 * 1024 * 1024));
    var offset = 4;
    var streamInfo = const _StreamInfo();
    Map<String, String> comments = const {};
    Uint8List? artwork;
    String? mime;
    while (offset + 4 <= bytes.length) {
      final header = bytes[offset];
      final last = (header & 0x80) != 0;
      final type = header & 0x7F;
      final size = (bytes[offset + 1] << 16) | (bytes[offset + 2] << 8) | bytes[offset + 3];
      final start = offset + 4;
      if (start + size > bytes.length) break;
      final block = Uint8List.sublistView(bytes, start, start + size);
      if (type == 0) streamInfo = _parseStreamInfo(block);
      if (type == 4) comments = _parseVorbisComments(block);
      if (type == 6) {
        final picture = _parseFlacPicture(block);
        if (picture != null) {
          artwork = picture.$2;
          mime = picture.$1;
        }
      }
      if (last) break;
      offset = start + size;
    }
    final encodedPicture = comments['metadata_block_picture'];
    if (encodedPicture != null) {
      final decoded = _decodeBase64Picture(encodedPicture);
      if (decoded != null) {
        artwork = decoded.$2;
        mime = decoded.$1;
      }
    }
    final duration = streamInfo.totalSamples != null && streamInfo.sampleRate != null
        ? Duration(
            milliseconds: (streamInfo.totalSamples! /
                    streamInfo.sampleRate! *
                    1000)
                .round(),
          )
        : null;
    return AudioTags(
      title: comments['title'],
      artist: comments['artist'],
      albumArtist: comments['albumartist'],
      album: comments['album'],
      genre: comments['genre'],
      year: int.tryParse(comments['date'] ?? comments['year'] ?? ''),
      trackNumber: _trackFrom(comments['tracknumber']),
      discNumber: _trackFrom(comments['discnumber']),
      replayGainTrack: _gainFromText(comments['replaygain_track_gain']),
      replayGainAlbum: _gainFromText(comments['replaygain_album_gain']),
      duration: duration,
      sampleRate: streamInfo.sampleRate,
      channels: streamInfo.channels,
      artwork: artwork,
      artworkMime: mime,
      lyrics: _nullIfEmpty(comments['lyrics'] ?? comments['unsyncedlyrics']),
      container: 'FLAC',
    );
  }

  static AudioTags _readOgg(RandomAccessFile raf, int length) {
    raf.setPositionSync(0);
    final bytes = raf.readSync(length.clamp(0, 32 * 1024 * 1024));
    Map<String, String> comments = const {};
    int? sampleRate;
    Duration? duration;

    // Find the comment packet: `\x03vorbis` (Vorbis) or `OpusTags` (Opus).
    final vorbisAt = _indexOfAscii(bytes, '\x03vorbis');
    final opusAt = _indexOfAscii(bytes, 'OpusTags');
    if (opusAt >= 0 && (vorbisAt < 0 || opusAt < vorbisAt)) {
      comments = _parseOpusTags(bytes, opusAt + 8);
    } else if (vorbisAt >= 0) {
      comments = _parseVorbisComments(Uint8List.sublistView(bytes, vorbisAt + 7));
    }

    // Identification header holds the sample rate (Vorbis) or input rate (Opus).
    final identAt = _indexOfAscii(bytes, '\x01vorbis');
    if (identAt >= 0 && identAt + 16 < bytes.length) {
      sampleRate = _uint32LE(bytes, identAt + 12);
    }

    // Duration from the last page's granule position and sample rate.
    final lastPage = _lastIndexOfAscii(bytes, 'OggS');
    if (lastPage >= 0 && lastPage + 14 < bytes.length) {
      final granule = _int64LE(bytes, lastPage + 6);
      var rate = sampleRate;
      if (rate == null) {
        final head = bytes.sublist(0, 64.min(bytes.length));
        final headIndex = _indexOfAscii(head, 'OpusHead');
        if (headIndex >= 0 && headIndex + 12 < head.length) {
          rate = _uint32LE(head, headIndex + 12);
        }
      }
      if (rate != null && rate > 0 && granule > 0) {
        duration = Duration(milliseconds: (granule / rate * 1000).round());
      }
    }

    final encodedPicture = comments['metadata_block_picture'];
    Uint8List? artwork;
    String? mime;
    if (encodedPicture != null) {
      final decoded = _decodeBase64Picture(encodedPicture);
      if (decoded != null) {
        artwork = decoded.$2;
        mime = decoded.$1;
      }
    }

    return AudioTags(
      title: comments['title'],
      artist: comments['artist'],
      albumArtist: comments['albumartist'],
      album: comments['album'],
      genre: comments['genre'],
      year: int.tryParse(comments['date'] ?? ''),
      trackNumber: _trackFrom(comments['tracknumber']),
      discNumber: _trackFrom(comments['discnumber']),
      replayGainTrack: _gainFromText(comments['replaygain_track_gain']),
      replayGainAlbum: _gainFromText(comments['replaygain_album_gain']),
      duration: duration,
      sampleRate: sampleRate,
      artwork: artwork,
      artworkMime: mime,
      lyrics: _nullIfEmpty(comments['lyrics'] ?? comments['unsyncedlyrics']),
      container: opusAt >= 0 ? 'OGG Opus' : 'OGG Vorbis',
    );
  }

  // --------------------------------------------------------------- write --

  /// Writes tags into [file].
  ///
  /// FLAC gets a rewritten VORBIS_COMMENT (and PICTURE) metadata block, Ogg
  /// Vorbis/Opus gets a rewritten comment packet with rebuilt page CRCs, and
  /// MP3/AIFF/APE-style files get ID3v2.4 frames. Every writer copies the
  /// audio payload untouched.
  static void write(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    Uint8List head;
    try {
      head = raf.readSync(8);
    } finally {
      raf.closeSync();
    }
    if (head.length >= 4 && String.fromCharCodes(head.take(4)) == 'fLaC') {
      VorbisTagWriter.writeFlac(
        file,
        tags,
        artwork: artwork,
        artworkMime: artworkMime,
      );
      return;
    }
    if (head.length >= 4 && String.fromCharCodes(head.take(4)) == 'OggS') {
      VorbisTagWriter.writeOgg(
        file,
        tags,
        artwork: artwork,
        artworkMime: artworkMime,
      );
      return;
    }
    if (head.length >= 8 && String.fromCharCodes(head.skip(4).take(4)) == 'ftyp') {
      Mp4TagIO.write(
        file,
        tags,
        artwork: artwork,
        artworkMime: artworkMime,
      );
      return;
    }
    _writeId3v2(file, tags, artwork: artwork, artworkMime: artworkMime);
  }

  static void _writeId3v2(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final length = raf.lengthSync();
    Uint8List existingHead;
    try {
      existingHead = raf.readSync(length < 10 ? length : 10);
    } finally {
      raf.closeSync();
    }
    var audioOffset = 0;
    if (existingHead.length >= 10 &&
        String.fromCharCodes(existingHead.take(3)) == 'ID3') {
      final size = _syncsafe(existingHead, 6);
      final flags = existingHead[5];
      audioOffset = 10 + size + ((flags & 0x10) != 0 ? 10 : 0);
    }

    final frames = BytesBuilder(copy: false);
    void text(String id, String? value) {
      if (value == null || value.isEmpty) return;
      frames.add(_frame(id, Uint8List.fromList([3, ...utf8.encode(value)])));
    }

    text('TIT2', tags.title);
    text('TPE1', tags.artist);
    text('TPE2', tags.albumArtist);
    text('TALB', tags.album);
    text('TCON', tags.genre);
    if (tags.year != null) text('TDRC', tags.year.toString());
    if (tags.trackNumber != null) {
      text('TRCK', tags.trackNumber.toString());
    }
    if (tags.discNumber != null) text('TPOS', tags.discNumber.toString());
    if (tags.replayGainTrack != null) {
      frames.add(_userTextFrame('REPLAYGAIN_TRACK_GAIN', '${tags.replayGainTrack} dB'));
    }
    if (tags.replayGainAlbum != null) {
      frames.add(_userTextFrame('REPLAYGAIN_ALBUM_GAIN', '${tags.replayGainAlbum} dB'));
    }
    if (tags.lyrics != null && tags.lyrics!.trim().isNotEmpty) {
      frames.add(_usltFrame(tags.lyrics!));
      final parsedLyrics = LrcParser.parse(tags.lyrics!);
      if (parsedLyrics.isSynced) {
        frames.add(_syltFrame(parsedLyrics));
      }
    }
    if (artwork != null && artwork.isNotEmpty) {
      frames.add(_apicFrame(artwork, artworkMime ?? 'image/jpeg'));
    }

    final payload = frames.takeBytes();
    // 1 KiB of padding keeps later edits cheap.
    final padded = Uint8List(payload.length + 1024)..setAll(0, payload);
    final header = Uint8List(10)
      ..setAll(0, ascii.encode('ID3'))
      ..[3] = 4
      ..[4] = 0
      ..[5] = 0;
    _writeSyncSafe(header, 6, padded.length);

    final source = file.openSync(mode: FileMode.read);
    Uint8List audio;
    try {
      source.setPositionSync(audioOffset);
      audio = source.readSync(length - audioOffset);
    } finally {
      source.closeSync();
    }

    final temp = File('${file.path}.sayuri-tag');
    final sink = temp.openSync(mode: FileMode.write);
    try {
      sink.writeFromSync(header);
      sink.writeFromSync(padded);
      sink.writeFromSync(audio);
    } finally {
      sink.closeSync();
    }
    temp.renameSync(file.path);
  }

  static Uint8List _frame(String id, Uint8List data) {
    final out = Uint8List(10 + data.length)
      ..setAll(0, ascii.encode(id));
    _writeSyncSafe(out, 4, data.length);
    out[8] = 0;
    out[9] = 0;
    out.setAll(10, data);
    return out;
  }

  static Uint8List _userTextFrame(String description, String value) {
    final data = Uint8List.fromList([
      3,
      ...utf8.encode(description),
      0,
      ...utf8.encode(value),
    ]);
    return _frame('TXXX', data);
  }

  static Uint8List _apicFrame(Uint8List image, String mime) {
    final data = Uint8List.fromList([
      0,
      ...latin1.encode(mime),
      0,
      3,
      0,
      ...image,
    ]);
    return _frame('APIC', data);
  }

  static Uint8List _usltFrame(String lyrics) {
    final data = Uint8List.fromList([
      3, // UTF-8
      ...ascii.encode('eng'),
      0, // empty content descriptor
      ...utf8.encode(lyrics),
    ]);
    return _frame('USLT', data);
  }

  static Uint8List _syltFrame(Lyrics lyrics) {
    final buf = BytesBuilder(copy: false)
      ..addByte(3) // UTF-8
      ..add(ascii.encode('eng'))
      ..addByte(2) // timestamp format: milliseconds
      ..addByte(1) // content type: lyrics
      ..addByte(0); // empty content descriptor
    for (final line in lyrics.lines) {
      buf.add(utf8.encode(line.text));
      buf.addByte(0);
      final ms = line.time.inMilliseconds;
      buf.add([
        (ms >> 24) & 0xFF,
        (ms >> 16) & 0xFF,
        (ms >> 8) & 0xFF,
        ms & 0xFF,
      ]);
    }
    return _frame('SYLT', buf.takeBytes());
  }

  static String? _decodeUsltFrame(Uint8List frame) {
    if (frame.length < 5) return null;
    final encoding = frame[0];
    final body = frame.sublist(4); // skip encoding + 3-byte language
    if (encoding == 1 || encoding == 2) {
      final decoded = _decodeUtf16(body, bigEndian: encoding == 2);
      final zero = decoded.indexOf('\u0000');
      return zero < 0 ? decoded : decoded.substring(zero + 1);
    }
    final zero = body.indexOf(0);
    final payload = zero < 0 ? body : body.sublist(zero + 1);
    return utf8.decode(payload, allowMalformed: true);
  }

  static String? _decodeSyltFrame(Uint8List frame) {
    if (frame.length < 7) return null;
    final encoding = frame[0];
    final format = frame[4]; // 2 = milliseconds
    if (format != 2) return null;
    var offset = 6; // encoding (1) + lang (3) + format (1) + type (1)
    if (encoding == 1 || encoding == 2) {
      while (offset + 1 < frame.length &&
          !(frame[offset] == 0 && frame[offset + 1] == 0)) {
        offset += 2;
      }
      offset += 2;
    } else {
      while (offset < frame.length && frame[offset] != 0) {
        offset++;
      }
      offset += 1;
    }
    final lines = <LyricLine>[];
    while (offset < frame.length) {
      int textEnd;
      String text;
      if (encoding == 1 || encoding == 2) {
        textEnd = offset;
        while (textEnd + 1 < frame.length &&
            !(frame[textEnd] == 0 && frame[textEnd + 1] == 0)) {
          textEnd += 2;
        }
        if (textEnd + 6 > frame.length) break;
        text = _decodeUtf16(
          Uint8List.sublistView(frame, offset, textEnd),
          bigEndian: encoding == 2,
        );
        offset = textEnd + 2;
      } else {
        textEnd = offset;
        while (textEnd < frame.length && frame[textEnd] != 0) {
          textEnd++;
        }
        if (textEnd + 5 > frame.length) break;
        text = utf8.decode(
          Uint8List.sublistView(frame, offset, textEnd),
          allowMalformed: true,
        );
        offset = textEnd + 1;
      }
      final ms = _uint32(frame, offset);
      offset += 4;
      lines.add(LyricLine(time: Duration(milliseconds: ms), text: text));
    }
    if (lines.isEmpty) return null;
    return Lyrics(lines: lines).toLrc();
  }

  // -------------------------------------------------------------- helpers --

  static String? _decodeTextFrame(Uint8List frame) {
    if (frame.isEmpty) return null;
    final encoding = frame[0];
    final body = frame.sublist(1);
    return switch (encoding) {
      0 || 3 => utf8.decode(body, allowMalformed: true),
      1 || 2 => _decodeUtf16(body, bigEndian: encoding == 2),
      _ => utf8.decode(body, allowMalformed: true),
    };
  }

  static String _decodeUtf16(Uint8List bytes, {required bool bigEndian}) {
    final units = <int>[];
    var start = 0;
    if (bytes.length >= 2 && bytes[0] == 0xFF && bytes[1] == 0xFE) {
      start = 2;
      bigEndian = false;
    } else if (bytes.length >= 2 && bytes[0] == 0xFE && bytes[1] == 0xFF) {
      start = 2;
      bigEndian = true;
    }
    for (var i = start; i + 1 < bytes.length; i += 2) {
      final unit = bigEndian
          ? (bytes[i] << 8) | bytes[i + 1]
          : bytes[i + 1] << 8 | bytes[i];
      if (unit == 0) break;
      units.add(unit);
    }
    return String.fromCharCodes(units);
  }

  static (String, String)? _decodeUserTextFrame(Uint8List frame) {
    if (frame.isEmpty) return null;
    final encoding = frame[0];
    final body = frame.sublist(1);
    if (encoding == 3) {
      final text = utf8.decode(body, allowMalformed: true);
      final zero = text.indexOf('\u0000');
      if (zero < 0) return (text, '');
      return (text.substring(0, zero), text.substring(zero + 1));
    }
    if (encoding == 1 || encoding == 2) {
      final decoded = _decodeUtf16(body, bigEndian: encoding == 2);
      final zero = decoded.indexOf('\u0000');
      if (zero < 0) return (decoded, '');
      return (decoded.substring(0, zero), decoded.substring(zero + 1));
    }
    final text = latin1.decode(body);
    final zero = text.indexOf('\u0000');
    if (zero < 0) return (text, '');
    return (text.substring(0, zero), text.substring(zero + 1));
  }

  static (String, Uint8List)? _decodeApicFrame(Uint8List frame) {
    if (frame.length < 4) return null;
    final encoding = frame[0];
    var offset = 1;
    var mimeEnd = offset;
    while (mimeEnd < frame.length && frame[mimeEnd] != 0) {
      mimeEnd++;
    }
    if (mimeEnd >= frame.length) return null;
    final mime = latin1.decode(frame.sublist(offset, mimeEnd));
    offset = mimeEnd + 1;
    if (offset >= frame.length) return null;
    offset++; // picture type
    if (encoding == 1 || encoding == 2) {
      while (offset + 1 < frame.length &&
          !(frame[offset] == 0 && frame[offset + 1] == 0)) {
        offset += 2;
      }
      offset += 2;
    } else {
      while (offset < frame.length && frame[offset] != 0) {
        offset++;
      }
      offset++;
    }
    if (offset >= frame.length) return null;
    return (mime.isEmpty ? 'image/jpeg' : mime, frame.sublist(offset));
  }

  /// Parses a Vorbis comment structure: vendor length + vendor, then the
  /// comment count and `KEY=VALUE` entries.
  static Map<String, String> _parseVorbisComments(Uint8List block) {
    final comments = <String, String>{};
    if (block.length < 8) return comments;
    final vendorLength = _uint32LE(block, 0);
    var offset = 4 + vendorLength;
    if (offset + 4 > block.length) return comments;
    final count = _uint32LE(block, offset);
    offset += 4;
    for (var i = 0; i < count && offset + 4 <= block.length; i++) {
      final size = _uint32LE(block, offset);
      offset += 4;
      if (size <= 0 || offset + size > block.length) break;
      final entry = utf8.decode(
        Uint8List.sublistView(block, offset, offset + size),
        allowMalformed: true,
      );
      offset += size;
      final eq = entry.indexOf('=');
      if (eq <= 0) continue;
      comments[entry.substring(0, eq).toLowerCase()] = entry.substring(eq + 1);
    }
    return comments;
  }

  static Map<String, String> _parseOpusTags(Uint8List bytes, int offset) {
    if (offset + 8 > bytes.length) return const {};
    return _parseVorbisComments(Uint8List.sublistView(bytes, offset));
  }

  static _StreamInfo _parseStreamInfo(Uint8List block) {
    if (block.length < 18) return const _StreamInfo();
    // Layout: min block (16), max block (16), min frame (24), max frame (24),
    // sample rate (20), channels (3), bits per sample (5), total samples (36).
    var bitOffset = 80;
    int readBits(int count) {
      var value = 0;
      for (var i = 0; i < count; i++) {
        final byte = block[bitOffset ~/ 8];
        final bit = 7 - (bitOffset % 8);
        value = (value << 1) | ((byte >> bit) & 1);
        bitOffset++;
      }
      return value;
    }

    final sampleRate = readBits(20);
    final channels = readBits(3) + 1;
    readBits(5); // bits per sample
    final totalSamples = readBits(36);
    return _StreamInfo(
      sampleRate: sampleRate == 0 ? null : sampleRate,
      channels: channels,
      totalSamples: totalSamples == 0 ? null : totalSamples,
    );
  }

  static (String, Uint8List)? _parseFlacPicture(Uint8List block) {
    if (block.length < 8) return null;
    var offset = 4; // picture type
    final mimeLength = _uint32BE(block, offset);
    offset += 4;
    if (offset + mimeLength > block.length) return null;
    final mime = latin1.decode(block.sublist(offset, offset + mimeLength));
    offset += mimeLength;
    if (offset + 4 > block.length) return null;
    final descLength = _uint32BE(block, offset);
    offset += 4 + descLength;
    // width, height, depth, colours = 16 bytes.
    offset += 16;
    if (offset + 4 > block.length) return null;
    final dataLength = _uint32BE(block, offset);
    offset += 4;
    if (offset + dataLength > block.length) return null;
    return (mime.isEmpty ? 'image/jpeg' : mime, block.sublist(offset, offset + dataLength));
  }

  static (String, Uint8List)? _decodeBase64Picture(String encoded) {
    try {
      final bytes = base64.decode(encoded);
      return _parseFlacPicture(bytes);
    } catch (_) {
      return null;
    }
  }

  static String? _nullIfEmpty(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  static String? _cleanGenre(String? value) {
    if (value == null) return null;
    final cleaned = value.replaceAllMapped(
      _bracketGenre,
      (m) => _genreName(int.tryParse(m.group(1)!) ?? -1) ?? m.group(0)!,
    );
    return _nullIfEmpty(cleaned);
  }

  static const Map<int, String> _id3Genres = {
    0: 'Blues', 1: 'Classic Rock', 2: 'Country', 3: 'Dance', 4: 'Disco',
    5: 'Funk', 6: 'Grunge', 7: 'Hip-Hop', 8: 'Jazz', 9: 'Metal',
    10: 'New Age', 11: 'Oldies', 12: 'Other', 13: 'Pop', 14: 'R&B',
    15: 'Rap', 16: 'Reggae', 17: 'Rock', 18: 'Techno', 19: 'Industrial',
    20: 'Alternative', 21: 'Ska', 22: 'Death Metal', 23: 'Pranks',
    24: 'Soundtrack', 25: 'Euro-Techno', 26: 'Ambient', 27: 'Trip-Hop',
    28: 'Vocal', 29: 'Jazz+Funk', 30: 'Fusion', 31: 'Trance',
    32: 'Classical', 33: 'Instrumental', 34: 'Acid', 35: 'House',
    36: 'Game', 37: 'Sound Clip', 38: 'Gospel', 39: 'Noise',
    40: 'Alternative Rock', 41: 'Bass', 42: 'Soul', 43: 'Punk',
    44: 'Space', 45: 'Meditative', 46: 'Instrumental Pop',
    47: 'Instrumental Rock', 48: 'Ethnic', 49: 'Gothic', 50: 'Darkwave',
    51: 'Techno-Industrial', 52: 'Electronic', 53: 'Pop-Folk', 54: 'Eurodance',
    55: 'Dream', 56: 'Southern Rock', 57: 'Comedy', 58: 'Cult',
    59: 'Gangsta', 60: 'Top 40', 61: 'Christian Rap', 62: 'Pop/Funk',
    63: 'Jungle', 64: 'Native American', 65: 'Cabaret', 66: 'New Wave',
    67: 'Psychedelic', 68: 'Rave', 69: 'Showtunes', 70: 'Trailer',
    71: 'Lo-Fi', 72: 'Tribal', 73: 'Acid Punk', 74: 'Acid Jazz',
    75: 'Polka', 76: 'Retro', 77: 'Musical', 78: 'Rock & Roll',
    79: 'Hard Rock', 80: 'Folk', 81: 'Folk-Rock', 82: 'National Folk',
    83: 'Swing', 84: 'Fast Fusion', 85: 'Bebop', 86: 'Latin', 87: 'Revival',
    88: 'Celtic', 89: 'Bluegrass', 90: 'Avantgarde', 91: 'Gothic Rock',
    92: 'Progressive Rock', 93: 'Psychedelic Rock', 94: 'Symphonic Rock',
    95: 'Slow Rock', 96: 'Big Band', 97: 'Chorus', 98: 'Easy Listening',
    99: 'Acoustic', 100: 'Humour', 101: 'Speech', 102: 'Chanson',
    103: 'Opera', 104: 'Chamber Music', 105: 'Sonata', 106: 'Symphony',
    107: 'Booty Bass', 108: 'Primus', 109: 'Porn Groove', 110: 'Satire',
    111: 'Slow Jam', 112: 'Club', 113: 'Tango', 114: 'Samba',
    115: 'Folklore', 116: 'Ballad', 117: 'Power Ballad', 118: 'Rhythmic Soul',
    119: 'Freestyle', 120: 'Duet', 121: 'Punk Rock', 122: 'Drum Solo',
    123: 'A Cappella', 124: 'Euro-House', 125: 'Dance Hall', 126: 'Goa',
    127: 'Drum & Bass', 128: 'Club-House', 129: 'Hardcore Techno',
    130: 'Terror', 131: 'Indie', 132: 'BritPop', 133: 'Afro-Punk',
    134: 'Polsk Punk', 135: 'Beat', 136: 'Christian Gangsta Rap',
    137: 'Heavy Metal', 138: 'Black Metal', 139: 'Crossover', 140: 'Contemporary Christian',
    141: 'Christian Rock', 142: 'Merengue', 143: 'Salsa', 144: 'Thrash Metal',
    145: 'Anime', 146: 'JPop', 147: 'Synthpop', 148: 'Abstract',
    149: 'Art Rock', 150: 'Baroque', 151: 'Bhangra', 152: 'Big Beat',
    153: 'Breakbeat', 154: 'Chillout', 155: 'Downtempo', 156: 'Dub',
    157: 'EBM', 158: 'Eclectic', 159: 'Electro', 160: 'Electroclash',
    161: 'Emo', 162: 'Experimental', 163: 'Garage', 164: 'Global',
    165: 'IDM', 166: 'Illbient', 167: 'Industro-Goth', 168: 'Jam Band',
    169: 'Krautrock', 170: 'Leftfield', 171: 'Lounge', 172: 'Math Rock',
    173: 'New Romantic', 174: 'Nu-Breakz', 175: 'Post-Punk', 176: 'Post-Rock',
    177: 'Psytrance', 178: 'Shoegaze', 179: 'Space Rock', 180: 'Trop Rock',
    181: 'World Music', 182: 'Neoclassical', 183: 'Audiobook', 184: 'Audio Theatre',
    185: 'Neue Deutsche Welle', 186: 'Podcast', 187: 'Indie Rock',
    188: 'G-Funk', 189: 'Dubstep', 190: 'Garage Rock', 191: 'Psybient',
  };

  static String? _genreName(int index) => _id3Genres[index];

  static int? _yearFrom(String? text) {
    if (text == null) return null;
    final match = RegExp(r'(\d{4})').firstMatch(text);
    if (match == null) return null;
    final year = int.tryParse(match.group(1)!);
    return year != null && year > 1000 && year < 3000 ? year : null;
  }

  static int? _trackFrom(String? text) {
    if (text == null) return null;
    final first = text.split('/').first.trim();
    final value = int.tryParse(first);
    return value != null && value > 0 ? value : null;
  }

  static double? _gainFromText(String? text) {
    if (text == null) return null;
    final match = RegExp(r'(-?[\d.]+)').firstMatch(text);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
  }

  static int _syncsafe(Uint8List bytes, int offset) =>
      ((bytes[offset] & 0x7F) << 21) |
      ((bytes[offset + 1] & 0x7F) << 14) |
      ((bytes[offset + 2] & 0x7F) << 7) |
      (bytes[offset + 3] & 0x7F);

  static void _writeSyncSafe(Uint8List bytes, int offset, int value) {
    bytes[offset] = (value >> 21) & 0x7F;
    bytes[offset + 1] = (value >> 14) & 0x7F;
    bytes[offset + 2] = (value >> 7) & 0x7F;
    bytes[offset + 3] = value & 0x7F;
  }

  static int _uint32(Uint8List bytes, int offset) =>
      (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];

  static int _uint32BE(Uint8List bytes, int offset) => _uint32(bytes, offset);

  static int _uint32LE(Uint8List bytes, int offset) =>
      bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);

  static int _int64LE(Uint8List bytes, int offset) {
    var value = 0;
    for (var i = 7; i >= 0; i--) {
      value = (value << 8) | bytes[offset + i];
    }
    return value;
  }

  static int _indexOfAscii(Uint8List haystack, String needle, [int start = 0]) {
    final pattern = latin1.encode(needle);
    for (var i = start; i + pattern.length <= haystack.length; i++) {
      var match = true;
      for (var j = 0; j < pattern.length; j++) {
        if (haystack[i + j] != pattern[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }

  static int _lastIndexOfAscii(Uint8List haystack, String needle) {
    final pattern = latin1.encode(needle);
    for (var i = haystack.length - pattern.length; i >= 0; i--) {
      var match = true;
      for (var j = 0; j < pattern.length; j++) {
        if (haystack[i + j] != pattern[j]) {
          match = false;
          break;
        }
      }
      if (match) return i;
    }
    return -1;
  }
}

class _StreamInfo {
  const _StreamInfo({this.sampleRate, this.channels, this.totalSamples});
  final int? sampleRate;
  final int? channels;
  final int? totalSamples;
}

extension on int {
  int min(int other) => this < other ? this : other;
}
