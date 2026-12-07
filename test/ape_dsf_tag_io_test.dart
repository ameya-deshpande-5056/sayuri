import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sayuri-g17-');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Uint8List makeFakeContainer(String magic, {int audioBytes = 128}) {
    final out = Uint8List(4 + audioBytes);
    out.setAll(0, ascii.encode(magic));
    for (var i = 0; i < audioBytes; i++) {
      out[4 + i] = (i * 7 + 13) & 0xFF;
    }
    return out;
  }

  Uint8List makeFakeDsf({int sampleRate = 2822400, int channels = 2}) {
    // 28-byte "DSD " + 52-byte "fmt " + 64-byte "data"
    final total = 28 + 52 + 64;
    final out = Uint8List(total);
    out.setAll(0, ascii.encode('DSD '));
    _writeUint64LE(out, 4, 28);
    _writeUint64LE(out, 12, total);
    _writeUint64LE(out, 20, 0); // no metadata initially

    out.setAll(28, ascii.encode('fmt '));
    _writeUint64LE(out, 36, 52);
    _writeUint32LE(out, 48, channels);
    _writeUint32LE(out, 52, sampleRate);
    _writeUint64LE(out, 60, sampleRate * 10); // 10 seconds

    out.setAll(80, ascii.encode('data'));
    for (var i = 84; i < total; i++) {
      out[i] = (i * 3) & 0xFF;
    }
    return out;
  }

  // Minimal 1x1 PNG bytes for artwork round-trip tests.
  final pngCover = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
    0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  ]);

  for (final entry in [
    ('song.ape', 'MAC ', 'APE'),
    ('song.wv', 'wvpk', 'WavPack'),
    ('song.tta', 'TTA1', 'TTA'),
  ]) {
    test('${entry.$3} (${entry.$2}) round-trips APEv2 tags and preserves audio', () {
      final file = File('${dir.path}/${entry.$1}');
      final original = makeFakeContainer(entry.$2);
      file.writeAsBytesSync(original);

      const input = AudioTags(
        title: 'Starlight',
        artist: 'Muse',
        albumArtist: 'Muse',
        album: 'Black Holes',
        genre: 'Rock',
        year: 2006,
        trackNumber: 2,
        discNumber: 1,
        replayGainTrack: -6.5,
        replayGainAlbum: -7.2,
        lyrics: '[00:10.00]Far away',
      );
      TagIO.write(file, input, artwork: pngCover, artworkMime: 'image/png');

      final readBack = TagIO.read(file);
      expect(readBack.container, entry.$3);
      expect(readBack.title, 'Starlight');
      expect(readBack.artist, 'Muse');
      expect(readBack.albumArtist, 'Muse');
      expect(readBack.album, 'Black Holes');
      expect(readBack.genre, 'Rock');
      expect(readBack.year, 2006);
      expect(readBack.trackNumber, 2);
      expect(readBack.discNumber, 1);
      expect(readBack.replayGainTrack, closeTo(-6.5, 0.01));
      expect(readBack.replayGainAlbum, closeTo(-7.2, 0.01));
      expect(readBack.lyrics, '[00:10.00]Far away');
      expect(readBack.artwork, pngCover);
      expect(readBack.artworkMime, 'image/png');

      // Re-writing replaces the previous APEv2 tag without duplicating it and
      // keeps the audio bytes untouched.
      TagIO.write(file, input.copyWith(title: 'Starlight (Remastered)'));
      final updated = TagIO.read(file);
      expect(updated.title, 'Starlight (Remastered)');
      final bytes = file.readAsBytesSync();
      expect(bytes.sublist(0, original.length), original);
    });
  }

  test('DSF (DSD ) round-trips ID3v2 tags, updates header, and reads stream info', () {
    final file = File('${dir.path}/track.dsf');
    final original = makeFakeDsf();
    file.writeAsBytesSync(original);

    final initial = TagIO.read(file);
    expect(initial.container, 'DSF');
    expect(initial.sampleRate, 2822400);
    expect(initial.channels, 2);
    expect(initial.duration, const Duration(seconds: 10));

    TagIO.write(
      file,
      const AudioTags(
        title: 'DSD Waltz',
        artist: 'Chopin',
        album: 'Nocturnes',
        year: 1841,
        trackNumber: 1,
      ),
      artwork: pngCover,
      artworkMime: 'image/png',
    );

    final readBack = TagIO.read(file);
    expect(readBack.container, 'DSF');
    expect(readBack.title, 'DSD Waltz');
    expect(readBack.artist, 'Chopin');
    expect(readBack.album, 'Nocturnes');
    expect(readBack.year, 1841);
    expect(readBack.trackNumber, 1);
    expect(readBack.artwork, pngCover);
    expect(readBack.duration, const Duration(seconds: 10));

    final bytes = file.readAsBytesSync();
    // Audio data (offset 28..original.length) must remain intact.
    expect(bytes.sublist(28, original.length), original.sublist(28));
  });
}

void _writeUint32LE(Uint8List b, int o, int v) {
  b[o] = v & 0xFF;
  b[o + 1] = (v >> 8) & 0xFF;
  b[o + 2] = (v >> 16) & 0xFF;
  b[o + 3] = (v >> 24) & 0xFF;
}

void _writeUint64LE(Uint8List b, int o, int v) {
  var value = v;
  for (var i = 0; i < 8; i++) {
    b[o + i] = value & 0xFF;
    value >>= 8;
  }
}
