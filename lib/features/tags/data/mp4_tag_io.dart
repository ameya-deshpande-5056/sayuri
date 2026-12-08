import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'tag_io.dart';

/// Clean-room ISO BMFF / MP4 (`ftyp`/`moov`/`udta`/`meta`/`ilst`) tag reader
/// and writer for `.m4a`, `.mp4` and `.alac` audio files.
class Mp4TagIO {
  const Mp4TagIO._();

  static const _genres = <String>[
    'Blues', 'Classic Rock', 'Country', 'Dance', 'Disco', 'Funk', 'Grunge',
    'Hip-Hop', 'Jazz', 'Metal', 'New Age', 'Oldies', 'Other', 'Pop', 'R&B',
    'Rap', 'Reggae', 'Rock', 'Techno', 'Industrial', 'Alternative', 'Ska',
    'Death Metal', 'Pranks', 'Soundtrack', 'Euro-Techno', 'Ambient',
    'Trip-Hop', 'Vocal', 'Jazz+Funk', 'Fusion', 'Trance', 'Classical',
    'Instrumental', 'Acid', 'House', 'Game', 'Sound Clip', 'Gospel', 'Noise',
    'AlternRock', 'Bass', 'Soul', 'Punk', 'Space', 'Meditative',
    'Instrumental Pop', 'Instrumental Rock', 'Ethnic', 'Gothic', 'Darkwave',
    'Techno-Industrial', 'Electronic', 'Pop-Folk', 'Eurodance', 'Dream',
    'Southern Rock', 'Comedy', 'Cult', 'Gangsta', 'Top 40', 'Christian Rap',
    'Pop/Funk', 'Jungle', 'Native American', 'Cabaret', 'New Wave',
    'Psychedelic', 'Rave', 'Showtunes', 'Trailer', 'Lo-Fi', 'Tribal',
    'Acid Punk', 'Acid Jazz', 'Polka', 'Retro', 'Musical', 'Rock & Roll',
    'Hard Rock',
  ];

  /// Reads metadata, duration, audio properties, artwork and lyrics from [raf].
  static AudioTags read(RandomAccessFile raf, int length) {
    final atoms = _scanTopLevel(raf, length);
    final moovAtom = atoms.where((a) => a.type == 'moov').firstOrNull;
    if (moovAtom == null) return const AudioTags(container: 'MP4');

    raf.setPositionSync(moovAtom.offset + moovAtom.headerSize);
    final moovBody = raf.readSync(moovAtom.size - moovAtom.headerSize);

    Duration? duration;
    int? sampleRate;
    int? channels;
    String? title, artist, albumArtist, album, genre, lyrics;
    int? year, trackNumber, discNumber;
    double? rgTrack, rgAlbum;
    Uint8List? artwork;
    String? artworkMime;
    final extraTags = <String, String>{};

    for (final child in _iterAtoms(moovBody)) {
      if (child.type == 'mvhd') {
        duration = _parseMvhd(child.body(moovBody));
      } else if (child.type == 'trak' && sampleRate == null) {
        final props = _parseTrakAudioProps(child.body(moovBody));
        sampleRate ??= props.$1;
        channels ??= props.$2;
      } else if (child.type == 'udta') {
        final udta = child.body(moovBody);
        for (final uChild in _iterAtoms(udta)) {
          if (uChild.type != 'meta') continue;
          final meta = uChild.body(udta);
          if (meta.length < 4) continue;
          // `meta` is a FullBox: 4 bytes of version+flags before child atoms.
          final metaChildren = Uint8List.sublistView(meta, 4);
          for (final mChild in _iterAtoms(metaChildren)) {
            if (mChild.type != 'ilst') continue;
            final ilst = mChild.body(metaChildren);
            for (final item in _iterAtoms(ilst)) {
              final itemBody = item.body(ilst);
              if (item.type == '----') {
                final freeform = _parseFreeform(itemBody);
                if (freeform != null) {
                  final key = freeform.$1.toUpperCase().replaceAll('_', '');
                  if (key == 'REPLAYGAINTRACKGAIN') {
                    rgTrack = _gainFromText(freeform.$2);
                  } else if (key == 'REPLAYGAINALBUMGAIN') {
                    rgAlbum = _gainFromText(freeform.$2);
                  } else if (freeform.$1.trim().isNotEmpty &&
                      freeform.$2.trim().isNotEmpty) {
                    extraTags[freeform.$1.trim()] = freeform.$2.trim();
                  }
                }
                continue;
              }
              final data = _firstDataAtom(itemBody);
              if (data == null) continue;
              switch (item.type) {
                case '\u00a9nam':
                  title = _decodeUtf8Data(data);
                case '\u00a9ART':
                  artist = _decodeUtf8Data(data);
                case 'aART':
                  albumArtist = _decodeUtf8Data(data);
                case '\u00a9alb':
                  album = _decodeUtf8Data(data);
                case '\u00a9gen':
                  genre = _decodeUtf8Data(data);
                case 'gnre':
                  if (genre == null && data.payload.length >= 2) {
                    final idx = ((data.payload[0] << 8) | data.payload[1]) - 1;
                    if (idx >= 0 && idx < _genres.length) {
                      genre = _genres[idx];
                    }
                  }
                case '\u00a9day':
                  final day = _decodeUtf8Data(data);
                  if (day != null) {
                    final m = RegExp(r'(\d{4})').firstMatch(day);
                    if (m != null) year = int.tryParse(m.group(1)!);
                  }
                case 'trkn':
                  if (data.payload.length >= 4) {
                    final n = (data.payload[2] << 8) | data.payload[3];
                    if (n > 0) trackNumber = n;
                  }
                case 'disk':
                  if (data.payload.length >= 4) {
                    final n = (data.payload[2] << 8) | data.payload[3];
                    if (n > 0) discNumber = n;
                  }
                case '\u00a9lyr':
                  lyrics = _decodeUtf8Data(data);
                case '\u00a9cmt':
                  final v = _nullIfEmpty(_decodeUtf8Data(data));
                  if (v != null) extraTags['Comment'] = v;
                case 'desc':
                  final v = _nullIfEmpty(_decodeUtf8Data(data));
                  if (v != null) extraTags['Description'] = v;
                case '\u00a9wrt':
                  final v = _nullIfEmpty(_decodeUtf8Data(data));
                  if (v != null) extraTags['Composer'] = v;
                case 'cprt':
                  final v = _nullIfEmpty(_decodeUtf8Data(data));
                  if (v != null) extraTags['Copyright'] = v;
                case '\u00a9too':
                  final v = _nullIfEmpty(_decodeUtf8Data(data));
                  if (v != null) extraTags['Encoder'] = v;
                case 'covr':
                  if (artwork == null && data.payload.isNotEmpty) {
                    artwork = Uint8List.fromList(data.payload);
                    artworkMime = switch (data.typeIndicator) {
                      14 => 'image/png',
                      13 => 'image/jpeg',
                      _ => _sniffImageMime(artwork),
                    };
                  }
              }
            }
          }
        }
      }
    }

    return AudioTags(
      title: _nullIfEmpty(title),
      artist: _nullIfEmpty(artist),
      albumArtist: _nullIfEmpty(albumArtist),
      album: _nullIfEmpty(album),
      genre: _nullIfEmpty(genre),
      year: year,
      trackNumber: trackNumber,
      discNumber: discNumber,
      replayGainTrack: rgTrack,
      replayGainAlbum: rgAlbum,
      duration: duration,
      sampleRate: sampleRate,
      channels: channels,
      artwork: artwork,
      artworkMime: artworkMime,
      lyrics: _nullIfEmpty(lyrics),
      composer: _nullIfEmpty(extraTags['Composer']),
      releaseType: _nullIfEmpty(extraTags['ReleaseType']),
      container: 'MP4',
      extraTags: Map.unmodifiable(extraTags),
    );
  }

  /// Writes [tags] (and optional [artwork]) to an MP4/M4A [file], updating
  /// `moov/udta/meta/ilst` and shifting `stco`/`co64` offsets if `moov`
  /// precedes `mdat` and grows beyond any adjacent `free` atom.
  static void write(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final raf = file.openSync(mode: FileMode.read);
    final int length;
    final List<_AtomSpan> topLevel;
    final Uint8List oldMoov;
    try {
      length = raf.lengthSync();
      topLevel = _scanTopLevel(raf, length);
      final moovSpan = topLevel.where((a) => a.type == 'moov').firstOrNull;
      if (moovSpan == null) {
        throw TagWriteException('MP4 file has no moov atom');
      }
      raf.setPositionSync(moovSpan.offset + moovSpan.headerSize);
      oldMoov = raf.readSync(moovSpan.size - moovSpan.headerSize);
    } finally {
      raf.closeSync();
    }

    final moovSpan = topLevel.firstWhere((a) => a.type == 'moov');
    final mdatSpan = topLevel.where((a) => a.type == 'mdat').firstOrNull;

    final newIlst = _buildIlst(tags, artwork: artwork, artworkMime: artworkMime);
    final newMeta = _buildMeta(newIlst);
    final newUdta = _rebuildUdta(oldMoov, newMeta);
    final rebuiltMoovBody = _rebuildMoovBody(oldMoov, newUdta);
    var newMoovAtom = _wrapAtom('moov', rebuiltMoovBody);

    final moovBeforeMdat =
        mdatSpan != null && moovSpan.offset < mdatSpan.offset;
    final padding = moovBeforeMdat ? _wrapAtom('free', Uint8List(4096)) : Uint8List(0);
    final delta = (newMoovAtom.length + padding.length) - moovSpan.size;

    if (moovBeforeMdat && delta != 0) {
      final adjustedBody = _shiftChunkOffsets(
        rebuiltMoovBody,
        minOffset: mdatSpan.offset,
        delta: delta,
      );
      newMoovAtom = _wrapAtom('moov', adjustedBody);
    }

    final temp = File('${file.path}.sayuri-tag');
    final source = file.openSync(mode: FileMode.read);
    final sink = temp.openSync(mode: FileMode.write);
    try {
      for (final atom in topLevel) {
        if (atom.type == 'moov') {
          sink.writeFromSync(newMoovAtom);
          if (padding.isNotEmpty) sink.writeFromSync(padding);
        } else {
          _copyRange(source, sink, atom.offset, atom.size);
        }
      }
    } finally {
      source.closeSync();
      sink.closeSync();
    }
    temp.renameSync(file.path);
  }

  // ----------------------------------------------------------- atom scanning --

  static List<_AtomSpan> _scanTopLevel(RandomAccessFile raf, int length) {
    final spans = <_AtomSpan>[];
    var offset = 0;
    final header = Uint8List(16);
    while (offset + 8 <= length) {
      raf.setPositionSync(offset);
      final read = raf.readIntoSync(header, 0, 8);
      if (read < 8) break;
      var size = _u32(header, 0);
      final type = latin1.decode(header.sublist(4, 8));
      var headerSize = 8;
      if (size == 1) {
        if (offset + 16 > length) break;
        raf.readIntoSync(header, 8, 16);
        size = _u64(header, 8);
        headerSize = 16;
      } else if (size == 0) {
        size = length - offset;
      }
      if (size < headerSize || offset + size > length) break;
      spans.add(_AtomSpan(
        type: type,
        offset: offset,
        size: size,
        headerSize: headerSize,
      ));
      offset += size;
    }
    return spans;
  }

  static Iterable<_MemAtom> _iterAtoms(Uint8List bytes) sync* {
    var offset = 0;
    while (offset + 8 <= bytes.length) {
      var size = _u32(bytes, offset);
      final type = latin1.decode(Uint8List.sublistView(bytes, offset + 4, offset + 8));
      var headerSize = 8;
      if (size == 1) {
        if (offset + 16 > bytes.length) break;
        size = _u64(bytes, offset + 8);
        headerSize = 16;
      } else if (size == 0) {
        size = bytes.length - offset;
      }
      if (size < headerSize || offset + size > bytes.length) break;
      yield _MemAtom(
        type: type,
        offset: offset,
        size: size,
        headerSize: headerSize,
      );
      offset += size;
    }
  }

  // ----------------------------------------------------------- reading helpers --

  static Duration? _parseMvhd(Uint8List mvhd) {
    if (mvhd.length < 20) return null;
    final version = mvhd[0];
    if (version == 0 && mvhd.length >= 20) {
      final timescale = _u32(mvhd, 12);
      final duration = _u32(mvhd, 16);
      if (timescale <= 0) return null;
      return Duration(milliseconds: (duration * 1000 / timescale).round());
    }
    if (version == 1 && mvhd.length >= 32) {
      final timescale = _u32(mvhd, 20);
      final duration = _u64(mvhd, 24);
      if (timescale <= 0) return null;
      return Duration(milliseconds: (duration * 1000 / timescale).round());
    }
    return null;
  }

  static (int?, int?) _parseTrakAudioProps(Uint8List trak) {
    for (final child in _iterAtoms(trak)) {
      if (child.type != 'mdia') continue;
      final mdia = child.body(trak);
      for (final m in _iterAtoms(mdia)) {
        if (m.type != 'minf') continue;
        final minf = m.body(mdia);
        for (final n in _iterAtoms(minf)) {
          if (n.type != 'stbl') continue;
          final stbl = n.body(minf);
          for (final s in _iterAtoms(stbl)) {
            if (s.type != 'stsd') continue;
            final stsd = s.body(stbl);
            // FullBox (4) + entry_count (4) + sample entry header (8) +
            // reserved (6) + data_ref_index (2) + reserved (8) +
            // channelcount (2) + samplesize (2) + pre_defined (2) + reserved (2) +
            // samplerate (4, 16.16 fixed-point)
            if (stsd.length >= 44) {
              final entryType = latin1.decode(Uint8List.sublistView(stsd, 12, 16));
              const audioEntries = {
                'mp4a', 'alac', 'ac-3', 'ec-3', 'mlpa', 'Opus', 'fLaC',
              };
              if (audioEntries.contains(entryType)) {
                final channels = (stsd[32] << 8) | stsd[33];
                final sampleRate = _u32(stsd, 40) >> 16;
                return (
                  sampleRate > 0 ? sampleRate : null,
                  channels > 0 ? channels : null,
                );
              }
            }
          }
        }
      }
    }
    return (null, null);
  }

  static _DataAtom? _firstDataAtom(Uint8List itemBody) {
    for (final child in _iterAtoms(itemBody)) {
      if (child.type != 'data') continue;
      final body = child.body(itemBody);
      if (body.length < 8) continue;
      final typeIndicator = _u32(body, 0);
      return _DataAtom(
        typeIndicator: typeIndicator,
        payload: Uint8List.sublistView(body, 8),
      );
    }
    return null;
  }

  static (String, String)? _parseFreeform(Uint8List itemBody) {
    String? name;
    String? value;
    for (final child in _iterAtoms(itemBody)) {
      final body = child.body(itemBody);
      if (child.type == 'name' && body.length > 4) {
        name = utf8.decode(Uint8List.sublistView(body, 4), allowMalformed: true);
      } else if (child.type == 'data' && body.length > 8) {
        value = utf8.decode(Uint8List.sublistView(body, 8), allowMalformed: true);
      }
    }
    if (name == null || value == null) return null;
    return (name, value);
  }

  static String? _decodeUtf8Data(_DataAtom data) {
    if (data.payload.isEmpty) return null;
    return utf8.decode(data.payload, allowMalformed: true).trim();
  }

  // ----------------------------------------------------------- writing helpers --

  static Uint8List _buildIlst(
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
  }) {
    final out = BytesBuilder(copy: false);

    void addText(String atomType, String? value) {
      if (value == null || value.isEmpty) return;
      out.add(_wrapAtom(atomType, _dataAtom(1, utf8.encode(value))));
    }

    addText('\u00a9nam', tags.title);
    addText('\u00a9ART', tags.artist);
    addText('aART', tags.albumArtist);
    addText('\u00a9alb', tags.album);
    addText('\u00a9gen', tags.genre);
    if (tags.year != null) addText('\u00a9day', tags.year.toString());
    if (tags.trackNumber != null) {
      final n = tags.trackNumber!;
      out.add(_wrapAtom(
        'trkn',
        _dataAtom(0, [0, 0, (n >> 8) & 0xFF, n & 0xFF, 0, 0, 0, 0]),
      ));
    }
    if (tags.discNumber != null) {
      final d = tags.discNumber!;
      out.add(_wrapAtom(
        'disk',
        _dataAtom(0, [0, 0, (d >> 8) & 0xFF, d & 0xFF, 0, 0]),
      ));
    }
    addText('\u00a9lyr', tags.lyrics);
    addText('\u00a9wrt', tags.composer);
    if (tags.releaseType != null && tags.releaseType!.trim().isNotEmpty) {
      out.add(_freeformAtom(
        'com.apple.iTunes',
        'RELEASETYPE',
        tags.releaseType!.trim(),
      ));
    }
    if (tags.replayGainTrack != null) {
      out.add(_freeformAtom(
        'com.apple.iTunes',
        'replaygain_track_gain',
        '${tags.replayGainTrack} dB',
      ));
    }
    if (tags.replayGainAlbum != null) {
      out.add(_freeformAtom(
        'com.apple.iTunes',
        'replaygain_album_gain',
        '${tags.replayGainAlbum} dB',
      ));
    }
    if (artwork != null && artwork.isNotEmpty) {
      final isPng = (artworkMime ?? _sniffImageMime(artwork)).contains('png');
      out.add(_wrapAtom('covr', _dataAtom(isPng ? 14 : 13, artwork)));
    }
    addText('\u00a9too', 'Sayuri');

    return _wrapAtom('ilst', out.takeBytes());
  }

  static Uint8List _dataAtom(int typeIndicator, List<int> payload) {
    final buf = BytesBuilder(copy: false);
    buf.add(_be32(typeIndicator));
    buf.add(const [0, 0, 0, 0]); // locale
    buf.add(payload);
    return _wrapAtom('data', buf.takeBytes());
  }

  static Uint8List _freeformAtom(String mean, String name, String value) {
    final buf = BytesBuilder(copy: false);
    buf.add(_wrapAtom('mean', Uint8List.fromList([0, 0, 0, 0, ...utf8.encode(mean)])));
    buf.add(_wrapAtom('name', Uint8List.fromList([0, 0, 0, 0, ...utf8.encode(name)])));
    buf.add(_dataAtom(1, utf8.encode(value)));
    return _wrapAtom('----', buf.takeBytes());
  }

  static Uint8List _buildMeta(Uint8List ilstAtom) {
    // FullBox header (4 zero bytes) + hdlr ('mdir'/'appl') + ilst.
    final hdlrPayload = Uint8List.fromList([
      0, 0, 0, 0, // version + flags
      0, 0, 0, 0, // pre_defined
      ...latin1.encode('mdir'),
      ...latin1.encode('appl'),
      0, 0, 0, 0, // reserved
      0, 0, 0, 0,
      0, 0, 0, 0,
      0, // empty name
    ]);
    final body = BytesBuilder(copy: false)
      ..add(const [0, 0, 0, 0])
      ..add(_wrapAtom('hdlr', hdlrPayload))
      ..add(ilstAtom);
    return _wrapAtom('meta', body.takeBytes());
  }

  static Uint8List _rebuildUdta(Uint8List oldMoov, Uint8List newMeta) {
    final out = BytesBuilder(copy: false);
    for (final child in _iterAtoms(oldMoov)) {
      if (child.type != 'udta') continue;
      final udta = child.body(oldMoov);
      for (final uChild in _iterAtoms(udta)) {
        if (uChild.type != 'meta') {
          out.add(Uint8List.sublistView(udta, uChild.offset, uChild.offset + uChild.size));
        }
      }
    }
    out.add(newMeta);
    return _wrapAtom('udta', out.takeBytes());
  }

  static Uint8List _rebuildMoovBody(Uint8List oldMoov, Uint8List newUdta) {
    final out = BytesBuilder(copy: false);
    for (final child in _iterAtoms(oldMoov)) {
      if (child.type == 'udta') continue;
      out.add(Uint8List.sublistView(oldMoov, child.offset, child.offset + child.size));
    }
    out.add(newUdta);
    return out.takeBytes();
  }

  /// Shifts `stco` / `co64` chunk offsets >= [minOffset] by [delta] across
  /// every `trak` inside [moovBody].
  static Uint8List _shiftChunkOffsets(
    Uint8List moovBody, {
    required int minOffset,
    required int delta,
  }) {
    final copy = Uint8List.fromList(moovBody);
    _shiftContainer(copy, 0, copy.length, minOffset: minOffset, delta: delta);
    return copy;
  }

  static void _shiftContainer(
    Uint8List buf,
    int start,
    int end, {
    required int minOffset,
    required int delta,
  }) {
    const containers = {'trak', 'mdia', 'minf', 'stbl'};
    var offset = start;
    while (offset + 8 <= end) {
      var size = _u32(buf, offset);
      final type = latin1.decode(Uint8List.sublistView(buf, offset + 4, offset + 8));
      var headerSize = 8;
      if (size == 1) {
        if (offset + 16 > end) break;
        size = _u64(buf, offset + 8);
        headerSize = 16;
      } else if (size == 0) {
        size = end - offset;
      }
      if (size < headerSize || offset + size > end) break;
      final bodyStart = offset + headerSize;
      final bodyEnd = offset + size;
      if (containers.contains(type)) {
        _shiftContainer(buf, bodyStart, bodyEnd, minOffset: minOffset, delta: delta);
      } else if (type == 'stco' && bodyEnd - bodyStart >= 8) {
        final count = _u32(buf, bodyStart + 4);
        for (var i = 0; i < count; i++) {
          final pos = bodyStart + 8 + i * 4;
          if (pos + 4 > bodyEnd) break;
          final val = _u32(buf, pos);
          if (val >= minOffset) _writeU32(buf, pos, val + delta);
        }
      } else if (type == 'co64' && bodyEnd - bodyStart >= 8) {
        final count = _u32(buf, bodyStart + 4);
        for (var i = 0; i < count; i++) {
          final pos = bodyStart + 8 + i * 8;
          if (pos + 8 > bodyEnd) break;
          final val = _u64(buf, pos);
          if (val >= minOffset) _writeU64(buf, pos, val + delta);
        }
      }
      offset += size;
    }
  }

  // ----------------------------------------------------------------- utils --

  static void _copyRange(
    RandomAccessFile source,
    RandomAccessFile sink,
    int start,
    int length,
  ) {
    source.setPositionSync(start);
    const chunkSize = 1024 * 1024;
    var remaining = length;
    final buffer = Uint8List(chunkSize);
    while (remaining > 0) {
      final toRead = remaining < chunkSize ? remaining : chunkSize;
      final read = source.readIntoSync(buffer, 0, toRead);
      if (read <= 0) break;
      sink.writeFromSync(buffer, 0, read);
      remaining -= read;
    }
  }

  static Uint8List _wrapAtom(String type, Uint8List body) {
    assert(type.length == 4);
    final out = Uint8List(8 + body.length);
    _writeU32(out, 0, out.length);
    for (var i = 0; i < 4; i++) {
      out[4 + i] = type.codeUnitAt(i) & 0xFF;
    }
    out.setAll(8, body);
    return out;
  }

  static Uint8List _be32(int v) => Uint8List.fromList([
        (v >> 24) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 8) & 0xFF,
        v & 0xFF,
      ]);

  static void _writeU32(Uint8List b, int offset, int v) {
    b[offset] = (v >> 24) & 0xFF;
    b[offset + 1] = (v >> 16) & 0xFF;
    b[offset + 2] = (v >> 8) & 0xFF;
    b[offset + 3] = v & 0xFF;
  }

  static void _writeU64(Uint8List b, int offset, int v) {
    _writeU32(b, offset, (v >> 32) & 0xFFFFFFFF);
    _writeU32(b, offset + 4, v & 0xFFFFFFFF);
  }

  static int _u32(Uint8List b, int offset) =>
      (b[offset] << 24) |
      (b[offset + 1] << 16) |
      (b[offset + 2] << 8) |
      b[offset + 3];

  static int _u64(Uint8List b, int offset) =>
      (_u32(b, offset) << 32) | _u32(b, offset + 4);

  static String? _nullIfEmpty(String? v) =>
      v == null || v.trim().isEmpty ? null : v.trim();

  static double? _gainFromText(String? text) {
    if (text == null) return null;
    final match = RegExp(r'(-?[\d.]+)').firstMatch(text);
    if (match == null) return null;
    return double.tryParse(match.group(1)!);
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
}

class _AtomSpan {
  const _AtomSpan({
    required this.type,
    required this.offset,
    required this.size,
    required this.headerSize,
  });

  final String type;
  final int offset;
  final int size;
  final int headerSize;
}

class _MemAtom {
  const _MemAtom({
    required this.type,
    required this.offset,
    required this.size,
    required this.headerSize,
  });

  final String type;
  final int offset;
  final int size;
  final int headerSize;

  Uint8List body(Uint8List parent) =>
      Uint8List.sublistView(parent, offset + headerSize, offset + size);
}

class _DataAtom {
  const _DataAtom({required this.typeIndicator, required this.payload});

  final int typeIndicator;
  final Uint8List payload;
}
