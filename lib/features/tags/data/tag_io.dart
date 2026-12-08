import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../../lyrics/data/lrc.dart';
import 'ape_tag_io.dart';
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
    this.composer,
    this.releaseType,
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
    this.extraTags = const {},
  });

  final String? title;
  final String? artist;
  final String? albumArtist;
  final String? album;
  final String? genre;
  final int? year;
  final int? trackNumber;
  final int? discNumber;

  /// Writer credit (ID3 TCOM, Vorbis COMPOSER, MP4 ©wrt) and the release kind
  /// (Album/EP/Single/Live/Remix) the tag editor exposes (G43).
  final String? composer;
  final String? releaseType;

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
  final Map<String, String> extraTags;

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
    String? composer,
    String? releaseType,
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
        composer: composer ?? this.composer,
        releaseType: releaseType ?? this.releaseType,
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
        extraTags: extraTags,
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

/// Reads the tags of [path] on a background isolate.
///
/// [TagIO.read] parses synchronously, and the FLAC and Ogg readers pull up to
/// 64 MB of the file into memory to reach the picture block and the last page,
/// so a library scan that reads every song on the UI isolate stalls frames.
/// The scan uses this; a single file opened from a screen can keep calling
/// [TagIO.read] directly. A failure (unreadable file, unsupported container)
/// propagates to the caller just as the synchronous read would.
Future<AudioTags> readTagsOffThread(String path) =>
    Isolate.run(() => TagIO.read(File(path)));

/// Reads tags and file sizes for a batch of [paths] inside a single worker
/// isolate so large scans pay the isolate-spawn cost once per chunk instead of
/// once per file.
Future<List<({String path, AudioTags? tags, int sizeBytes, String? error})>>
    readTagsBatchOffThread(List<String> paths) => Isolate.run(() {
          return [
            for (final path in paths)
              () {
                try {
                  final file = File(path);
                  final size = file.statSync().size;
                  final tags = TagIO.read(file);
                  return (
                    path: path,
                    tags: tags,
                    sizeBytes: size,
                    error: null,
                  );
                } catch (error) {
                  return (
                    path: path,
                    tags: null,
                    sizeBytes: 0,
                    error: '$error',
                  );
                }
              }(),
          ];
        });

/// Reads and writes embedded tags without a native dependency.
class TagIO {
  const TagIO._();

  static const int _id3v1Size = 128;

  /// How much of an Ogg file's tail is read to find the last page.
  ///
  /// An Ogg page is at most 27 + 255 + 255 * 255 = 65,307 bytes, so the start
  /// of the file's last page is always inside this window.
  static const int _oggTailBytes = 128 * 1024;

  /// Bytes this reader pulled from disk for the most recent [read].
  ///
  /// A diagnostic for tests and profiling: a tag read must stay proportional to
  /// the metadata blocks, not to the audio, so a scan never loads whole files.
  /// It is per isolate, so a scan reading on a worker records it there.
  static int lastBytesRead = 0;

  // ---------------------------------------------------------------- read --

  static AudioTags read(File file) {
    lastBytesRead = 0;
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
      if (signature == 'DSD ') {
        return _readDsf(raf, length);
      }
      if (signature == 'MAC ' || signature == 'wvpk' || signature == 'TTA1') {
        final container = switch (signature) {
          'MAC ' => 'APE',
          'wvpk' => 'WavPack',
          _ => 'TTA',
        };
        return ApeTagIO.read(raf, length, container: container) ??
            _readId3v1(raf, length) ??
            AudioTags(container: container);
      }
      if (String.fromCharCodes(head.take(3)) == 'ID3') {
        final tags = _readId3v2(raf, length);
        if (!tags.isEmpty) return tags;
        return ApeTagIO.read(raf, length, container: 'APEv2') ??
            _withId3v1Fallback(raf, length, tags);
      }
      // RIFF/WAVE may embed an ID3 chunk.
      if (String.fromCharCodes(head.take(4)) == 'RIFF') {
        final tags = _readRiffId3(raf, length);
        if (tags != null) return tags;
      }
      final ape = ApeTagIO.read(raf, length, container: 'APEv2');
      if (ape != null) return ape;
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

  static AudioTags _readId3v2(RandomAccessFile raf, int length) =>
      _readId3v2At(raf, 0, length);

  static AudioTags _readId3v2At(
    RandomAccessFile raf,
    int startOffset,
    int length,
  ) {
    raf.setPositionSync(startOffset);
    final header = _readCounted(raf, 10);
    if (header.length < 10 || String.fromCharCodes(header.take(3)) != 'ID3') {
      return const AudioTags(container: 'ID3');
    }
    final major = header[3];
    final flags = header[5];
    final tagEnd = (startOffset + 10 + _syncsafe(header, 6)).clamp(0, length);
    var offset = startOffset + 10;
    if ((flags & 0x40) != 0) {
      // Extended header: its size field starts the tag body.
      raf.setPositionSync(offset);
      final ext = _readCounted(raf, 4);
      if (ext.length < 4) return const AudioTags(container: 'ID3');
      offset += major >= 4 ? _syncsafe(ext, 0) : _uint32(ext, 0) + 4;
    }
    final frames = _Id3Frames();
    while (offset + 10 <= tagEnd) {
      raf.setPositionSync(offset);
      final frameHeader = _readCounted(raf, 10);
      if (frameHeader.length < 10) break;
      final id = String.fromCharCodes(frameHeader.sublist(0, 4));
      if (!_id3FrameId.hasMatch(id)) break; // padding
      final size =
          major >= 4 ? _syncsafe(frameHeader, 4) : _uint32(frameHeader, 4);
      if (size <= 0 || offset + 10 + size > tagEnd) break;
      // Only the frames the reader understands are read. PRIV, GEOB, embedded
      // documents and other payloads are skipped by seeking, so a tag with
      // megabytes of them never has to sit in memory to find a title.
      if (_usedId3Frames.contains(id)) {
        frames.add(id, _readCounted(raf, size));
      }
      offset += 10 + size;
    }
    return frames.toTags(major);
  }

  static AudioTags _readDsf(RandomAccessFile raf, int length) {
    if (length < 28) return const AudioTags(container: 'DSF');
    raf.setPositionSync(0);
    final dsd = _readCounted(raf, 28);
    if (dsd.length < 28) return const AudioTags(container: 'DSF');
    final metadataOffset = _uint64LE(dsd, 20);

    int? channels;
    int? sampleRate;
    Duration? duration;
    if (length >= 80) {
      raf.setPositionSync(28);
      final fmt = _readCounted(raf, 52);
      if (fmt.length >= 40 && String.fromCharCodes(fmt.take(4)) == 'fmt ') {
        channels = _uint32LE(fmt, 20);
        final rate = _uint32LE(fmt, 24);
        sampleRate = rate;
        final sampleCount = _uint64LE(fmt, 32);
        if (rate > 0 && sampleCount > 0) {
          duration = Duration(milliseconds: (sampleCount * 1000) ~/ rate);
        }
      }
    }

    if (metadataOffset >= 28 && metadataOffset + 10 <= length) {
      final id3 = _readId3v2At(raf, metadataOffset, length);
      return AudioTags(
        title: id3.title,
        artist: id3.artist,
        albumArtist: id3.albumArtist,
        album: id3.album,
        genre: id3.genre,
        year: id3.year,
        trackNumber: id3.trackNumber,
        discNumber: id3.discNumber,
        replayGainTrack: id3.replayGainTrack,
        replayGainAlbum: id3.replayGainAlbum,
        duration: id3.duration ?? duration,
        sampleRate: id3.sampleRate ?? sampleRate,
        channels: id3.channels ?? channels,
        artwork: id3.artwork,
        artworkMime: id3.artworkMime,
        lyrics: id3.lyrics,
        container: 'DSF',
      );
    }
    return AudioTags(
      duration: duration,
      sampleRate: sampleRate,
      channels: channels,
      container: 'DSF',
    );
  }

  static int _uint64LE(Uint8List b, int o) {
    var value = 0;
    for (var i = 7; i >= 0; i--) {
      value = (value << 8) | b[o + i];
    }
    return value;
  }

  static void _writeUint64LE(Uint8List b, int o, int v) {
    var value = v;
    for (var i = 0; i < 8; i++) {
      b[o + i] = value & 0xFF;
      value >>= 8;
    }
  }

  static final RegExp _bracketGenre = RegExp(r'\((\d{1,3})\)');

  static final RegExp _id3FrameId = RegExp(r'^[A-Z0-9]{4}$');

  /// The ID3 frames the reader understands; everything else is skipped unread.
  static const Set<String> _usedId3Frames = {
    'TIT2',
    'TPE1',
    'TPE2',
    'TALB',
    'TCON',
    'TDRC',
    'TYER',
    'TRCK',
    'TPOS',
    'USLT',
    'SYLT',
    'TXXX',
    'APIC',
  };

  /// Parses an ID3v2 tag that is already in memory, as the RIFF reader has it.
  static AudioTags _parseId3v2(Uint8List bytes, int major) {
    if (bytes.length < 10) return const AudioTags(container: 'ID3');
    var offset = 10;
    final flags = bytes[5];
    if ((flags & 0x40) != 0) {
      // Extended header: skip its size field.
      final extSize =
          major >= 4 ? _syncsafe(bytes, offset) : _uint32(bytes, offset) + 4;
      offset += extSize;
    }
    final frames = _Id3Frames();
    final end = bytes.length;
    while (offset + 10 <= end) {
      final id = String.fromCharCodes(bytes.sublist(offset, offset + 4));
      if (!_id3FrameId.hasMatch(id)) break;
      final size =
          major >= 4 ? _syncsafe(bytes, offset + 4) : _uint32(bytes, offset + 4);
      if (size <= 0 || offset + 10 + size > end) break;
      if (_usedId3Frames.contains(id)) {
        frames.add(
          id,
          Uint8List.sublistView(bytes, offset + 10, offset + 10 + size),
        );
      }
      offset += 10 + size;
    }
    return frames.toTags(major);
  }

  static AudioTags? _readRiffId3(RandomAccessFile raf, int length) {
    // Walk the RIFF chunk headers instead of scanning a fixed prefix of the
    // file: a WAV is nearly all audio, and the ID3 chunk usually follows it, so
    // the old 8 MB prefix read was both wasteful and blind past 8 MB.
    var offset = 12; // past `RIFF`, its size and `WAVE`
    while (offset + 8 <= length) {
      raf.setPositionSync(offset);
      final header = _readCounted(raf, 8);
      if (header.length < 8) break;
      final id = String.fromCharCodes(header.sublist(0, 4));
      final size = _uint32LE(header, 4);
      final start = offset + 8;
      if (id == 'ID3 ' || id == 'id3 ') {
        final chunk = _readCounted(raf, size.clamp(0, length - start));
        return _parseId3v2(chunk, chunk.length > 3 ? chunk[3] : 3);
      }
      if (size <= 0) break;
      // RIFF chunks are word-aligned.
      offset = start + size + (size.isOdd ? 1 : 0);
    }
    return null;
  }

  static AudioTags _readFlac(RandomAccessFile raf, int length) {
    // The caller has already checked the `fLaC` magic, so the metadata blocks
    // start at offset 4 and the audio frames follow the last metadata block.
    var offset = 4;
    var streamInfo = const _StreamInfo();
    Map<String, String> comments = const {};
    Uint8List? artwork;
    String? mime;
    while (offset + 4 <= length) {
      raf.setPositionSync(offset);
      final header = _readCounted(raf, 4);
      if (header.length < 4) break;
      final last = (header[0] & 0x80) != 0;
      final type = header[0] & 0x7F;
      final size = (header[1] << 16) | (header[2] << 8) | header[3];
      final start = offset + 4;
      if (start + size > length) break;
      // Only the blocks the tags come out of are read. PADDING, SEEKTABLE and
      // APPLICATION blocks can be megabytes and are skipped by seeking, and
      // the audio frames are never read for a tag read.
      if (type == 0 || type == 4 || type == 6) {
        final block = _readCounted(raf, size);
        if (type == 0) {
          streamInfo = _parseStreamInfo(block);
        } else if (type == 4) {
          comments = _parseVorbisComments(block);
        } else {
          final picture = _parseFlacPicture(block);
          if (picture != null) {
            artwork = picture.$2;
            mime = picture.$1;
          }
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
      composer: _nullIfEmpty(comments['composer']),
      releaseType: _nullIfEmpty(
        comments['releasetype'] ?? comments['musicbrainz_albumtype'],
      ),
      replayGainTrack: _gainFromText(comments['replaygain_track_gain']),
      replayGainAlbum: _gainFromText(comments['replaygain_album_gain']),
      duration: duration,
      sampleRate: streamInfo.sampleRate,
      channels: streamInfo.channels,
      artwork: artwork,
      artworkMime: mime,
      lyrics: _nullIfEmpty(comments['lyrics'] ?? comments['unsyncedlyrics']),
      container: 'FLAC',
      extraTags: _extractExtraVorbisTags(comments),
    );
  }

  /// The header packets at the start of an Ogg stream, read page by page.
  ///
  /// The identification packet holds the sample rate and the next one the
  /// comments; everything after them is audio, so the read stops there instead
  /// of pulling the whole file into memory.
  static List<Uint8List> _readOggHeaderPackets(
    RandomAccessFile raf,
    int length,
  ) {
    const maxPackets = 2;
    // A comment packet carries the embedded cover, so several megabytes is
    // legitimate; the whole-file read this replaced allowed 32 MB, and stopping
    // mid-packet would parse a truncated comment body and silently lose the
    // title and artist. The cap is only a guard against a corrupt stream that
    // never terminates a packet.
    const maxBytes = 64 * 1024 * 1024;
    final packets = <Uint8List>[];
    var pending = BytesBuilder(copy: false);
    var offset = 0;
    var readBytes = 0;
    while (offset + 27 <= length &&
        packets.length < maxPackets &&
        readBytes < maxBytes) {
      raf.setPositionSync(offset);
      final header = _readCounted(raf, 27);
      if (header.length < 27) break;
      if (!_startsWithAscii(header, 'OggS')) break;
      final segmentCount = header[26];
      final lacing = _readCounted(raf, segmentCount);
      if (lacing.length < segmentCount) break;
      var bodyLength = 0;
      for (final lace in lacing) {
        bodyLength += lace;
      }
      final body = _readCounted(raf, bodyLength);
      if (body.length < bodyLength) break;
      readBytes += 27 + segmentCount + bodyLength;
      var cursor = 0;
      for (final lace in lacing) {
        if (lace > 0) {
          pending.add(Uint8List.sublistView(body, cursor, cursor + lace));
        }
        cursor += lace;
        if (lace < 255) {
          packets.add(pending.takeBytes());
          pending = BytesBuilder(copy: false);
          if (packets.length >= maxPackets) break;
        }
      }
      offset += 27 + segmentCount + bodyLength;
    }
    if (pending.length > 0 && packets.length < maxPackets) {
      packets.add(pending.takeBytes());
    }
    return packets;
  }

  static AudioTags _readOgg(RandomAccessFile raf, int length) {
    Map<String, String> comments = const {};
    int? sampleRate;
    var isOpus = false;

    // Only the header packets are read: the identification packet holds the
    // rate, the next one the comments, and every packet after them is audio.
    for (final packet in _readOggHeaderPackets(raf, length)) {
      if (_startsWithAscii(packet, '\x01vorbis')) {
        if (packet.length >= 16) sampleRate = _uint32LE(packet, 12);
      } else if (_startsWithAscii(packet, 'OpusHead')) {
        isOpus = true;
        if (packet.length >= 16) sampleRate = _uint32LE(packet, 12);
      } else if (_startsWithAscii(packet, '\x03vorbis')) {
        comments = _parseVorbisComments(Uint8List.sublistView(packet, 7));
      } else if (_startsWithAscii(packet, 'OpusTags')) {
        isOpus = true;
        comments = _parseVorbisComments(Uint8List.sublistView(packet, 8));
      }
    }

    // Duration comes from the granule position of the last page, which lives in
    // the tail; the window above always contains the start of that page. Opus
    // granules always tick at 48 kHz whatever the input rate, so dividing by
    // the header's rate would report a wrong duration.
    Duration? duration;
    final granuleRate = isOpus ? 48000 : sampleRate;
    final tailStart = length > _oggTailBytes ? length - _oggTailBytes : 0;
    raf.setPositionSync(tailStart);
    final tail = _readCounted(raf, length - tailStart);
    final lastPage = _lastIndexOfAscii(tail, 'OggS');
    if (lastPage >= 0 && lastPage + 14 <= tail.length) {
      final granule = _int64LE(tail, lastPage + 6);
      if (granuleRate != null && granuleRate > 0 && granule > 0) {
        duration =
            Duration(milliseconds: (granule / granuleRate * 1000).round());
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
      composer: _nullIfEmpty(comments['composer']),
      releaseType: _nullIfEmpty(
        comments['releasetype'] ?? comments['musicbrainz_albumtype'],
      ),
      replayGainTrack: _gainFromText(comments['replaygain_track_gain']),
      replayGainAlbum: _gainFromText(comments['replaygain_album_gain']),
      duration: duration,
      sampleRate: sampleRate,
      artwork: artwork,
      artworkMime: mime,
      lyrics: _nullIfEmpty(comments['lyrics'] ?? comments['unsyncedlyrics']),
      container: isOpus ? 'OGG Opus' : 'OGG Vorbis',
      extraTags: _extractExtraVorbisTags(comments),
    );
  }

  static const _standardVorbisKeys = <String>{
    'title',
    'artist',
    'albumartist',
    'album',
    'genre',
    'date',
    'year',
    'tracknumber',
    'discnumber',
    'replaygain_track_gain',
    'replaygain_album_gain',
    'lyrics',
    'unsyncedlyrics',
    'metadata_block_picture',
  };

  static Map<String, String> _extractExtraVorbisTags(
    Map<String, String> comments,
  ) {
    final extra = <String, String>{};
    for (final entry in comments.entries) {
      final key = entry.key.trim().toLowerCase();
      final val = entry.value.trim();
      if (key.isEmpty || val.isEmpty || _standardVorbisKeys.contains(key)) {
        continue;
      }
      final label = key
          .split('_')
          .where((s) => s.isNotEmpty)
          .map((s) => s[0].toUpperCase() + s.substring(1))
          .join(' ');
      extra[label] = val;
    }
    return extra;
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
    if (head.length >= 4) {
      final sig = String.fromCharCodes(head.take(4));
      if (sig == 'DSD ') {
        _writeDsf(file, tags, artwork: artwork, artworkMime: artworkMime);
        return;
      }
      if (sig == 'MAC ' || sig == 'wvpk' || sig == 'TTA1') {
        ApeTagIO.write(
          file,
          tags,
          artwork: artwork,
          artworkMime: artworkMime,
        );
        return;
      }
    }
    _writeId3v2(file, tags, artwork: artwork, artworkMime: artworkMime);
  }

  static Uint8List _buildId3v2Tag(
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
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
    text('TCOM', tags.composer);
    if (tags.releaseType != null && tags.releaseType!.trim().isNotEmpty) {
      frames.add(_userTextFrame('RELEASETYPE', tags.releaseType!.trim()));
    }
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
    return Uint8List.fromList([...header, ...padded]);
  }

  static void _writeDsf(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final int length;
    final Uint8List dsdHeader;
    try {
      length = raf.lengthSync();
      if (length < 28) {
        throw TagWriteException('Invalid DSF file: header too short');
      }
      dsdHeader = raf.readSync(28);
    } finally {
      raf.closeSync();
    }
    final metadataOffset = _uint64LE(dsdHeader, 20);
    final audioEnd =
        (metadataOffset >= 28 && metadataOffset <= length) ? metadataOffset : length;
    final id3Bytes = _buildId3v2Tag(
      tags,
      artwork: artwork,
      artworkMime: artworkMime,
    );
    final newTotalSize = audioEnd + id3Bytes.length;
    final updatedHeader = Uint8List.fromList(dsdHeader);
    _writeUint64LE(updatedHeader, 12, newTotalSize);
    _writeUint64LE(updatedHeader, 20, audioEnd);

    final out = file.openSync(mode: FileMode.writeOnlyAppend);
    try {
      out.truncateSync(audioEnd);
      out.setPositionSync(audioEnd);
      out.writeFromSync(id3Bytes);
      out.setPositionSync(0);
      out.writeFromSync(updatedHeader);
    } finally {
      out.closeSync();
    }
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

    final tagBytes = _buildId3v2Tag(
      tags,
      artwork: artwork,
      artworkMime: artworkMime,
    );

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
      sink.writeFromSync(tagBytes);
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

  /// `readSync` that records the size for [lastBytesRead].
  static Uint8List _readCounted(RandomAccessFile raf, int size) {
    if (size <= 0) return Uint8List(0);
    final bytes = raf.readSync(size);
    lastBytesRead += bytes.length;
    return bytes;
  }

  static bool _startsWithAscii(Uint8List bytes, String prefix) {
    if (bytes.length < prefix.length) return false;
    final encoded = latin1.encode(prefix);
    for (var i = 0; i < encoded.length; i++) {
      if (bytes[i] != encoded[i]) return false;
    }
    return true;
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

/// Collects the ID3 frames the reader understands while a tag is walked.
///
/// Kept apart from the walk itself so the in-memory (RIFF) and streaming (MP3)
/// readers apply exactly the same frame rules, and an unused frame never has to
/// be decoded.
class _Id3Frames {
  String? title;
  String? artist;
  String? albumArtist;
  String? album;
  String? genre;
  String? yearText;
  String? trackText;
  String? discText;
  String? usltLyrics;
  String? syltLyrics;
  double? rgTrack;
  double? rgAlbum;
  Uint8List? artwork;
  String? artworkMime;
  final Map<String, String> extraTags = {};

  void add(String id, Uint8List frame) {
    switch (id) {
      case 'TIT2':
        title = TagIO._decodeTextFrame(frame);
      case 'TPE1':
        artist = TagIO._decodeTextFrame(frame);
      case 'TPE2':
        albumArtist = TagIO._decodeTextFrame(frame);
      case 'TALB':
        album = TagIO._decodeTextFrame(frame);
      case 'TCON':
        genre = TagIO._cleanGenre(TagIO._decodeTextFrame(frame));
      case 'TDRC':
      case 'TYER':
        yearText = TagIO._decodeTextFrame(frame);
      case 'TRCK':
        trackText = TagIO._decodeTextFrame(frame);
      case 'TPOS':
        discText = TagIO._decodeTextFrame(frame);
      case 'USLT':
        usltLyrics ??= TagIO._decodeUsltFrame(frame);
      case 'SYLT':
        syltLyrics ??= TagIO._decodeSyltFrame(frame);
      case 'COMM':
        final comment = TagIO._nullIfEmpty(TagIO._decodeUsltFrame(frame));
        if (comment != null) {
          extraTags.putIfAbsent('Comment', () => comment);
        }
      case 'TCOM':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['Composer'] = v;
      case 'TEXT':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['Lyricist'] = v;
      case 'TPUB':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['Publisher'] = v;
      case 'TCOP':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['Copyright'] = v;
      case 'TBPM':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['BPM'] = v;
      case 'TSSE':
        final v = TagIO._nullIfEmpty(TagIO._decodeTextFrame(frame));
        if (v != null) extraTags['Encoder'] = v;
      case 'TXXX':
        final txxx = TagIO._decodeUserTextFrame(frame);
        if (txxx != null) {
          final key = txxx.$1.toUpperCase().replaceAll('_', '');
          final value = TagIO._gainFromText(txxx.$2);
          if (key == 'REPLAYGAINTRACKGAIN') {
            rgTrack = value;
          } else if (key == 'REPLAYGAINALBUMGAIN') {
            rgAlbum = value;
          } else if (txxx.$1.trim().isNotEmpty && txxx.$2.trim().isNotEmpty) {
            extraTags[txxx.$1.trim()] = txxx.$2.trim();
          }
        }
      case 'APIC':
        final parsed = TagIO._decodeApicFrame(frame);
        if (parsed != null && artwork == null) {
          artwork = parsed.$2;
          artworkMime = parsed.$1;
        }
    }
  }

  AudioTags toTags(int major) => AudioTags(
        title: TagIO._nullIfEmpty(title),
        artist: TagIO._nullIfEmpty(artist),
        albumArtist: TagIO._nullIfEmpty(albumArtist),
        album: TagIO._nullIfEmpty(album),
        genre: TagIO._nullIfEmpty(genre),
        year: TagIO._yearFrom(yearText),
        trackNumber: TagIO._trackFrom(trackText),
        discNumber: TagIO._trackFrom(discText),
        composer: TagIO._nullIfEmpty(extraTags['Composer']),
        releaseType: TagIO._nullIfEmpty(
          extraTags['RELEASETYPE'] ?? extraTags['RELEASETYPE '],
        ),
        replayGainTrack: rgTrack,
        replayGainAlbum: rgAlbum,
        artwork: artwork,
        artworkMime: artworkMime,
        lyrics: TagIO._nullIfEmpty(syltLyrics ?? usltLyrics),
        container: 'ID3v2.$major',
        extraTags: Map.unmodifiable(extraTags),
      );
}

