import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

Uint8List fakeMp3() {
  // A short, non-ID3 payload standing in for audio frames.
  final bytes = Uint8List(2048);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = i % 251;
  }
  return bytes;
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('sayuri-tags');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  group('multi-value tag splitting', () {
    test('splits on the configured delimiters', () {
      const extended = TagDelimiters(artists: ',;/&');
      expect(splitArtists('A, B; C'), ['A', 'B', 'C']);
      expect(splitArtists('A, B & C', delimiters: extended), ['A', 'B', 'C']);
      expect(splitArtists('A; B/C', delimiters: extended), ['A', 'B', 'C']);
      expect(splitGenres('Rock; Pop'), ['Rock', 'Pop']);
    });

    test('keeps names like AC/DC intact', () {
      expect(splitArtists('AC/DC'), ['AC/DC']);
      expect(splitArtists('AC/DC, Nirvana'), ['AC/DC', 'Nirvana']);
    });

    test('removes duplicates and empty parts', () {
      expect(splitArtists('A, a, , B'), ['A', 'B']);
    });

    test('honours a custom delimiter set', () {
      const delimiters = TagDelimiters(artists: '|', genres: '|');
      expect(splitArtists('A|B', delimiters: delimiters), ['A', 'B']);
      expect(splitGenres('Rock|Pop', delimiters: delimiters), ['Rock', 'Pop']);
    });

    test('returns nothing for empty tags', () {
      expect(splitArtists(null), isEmpty);
      expect(splitArtists('   '), isEmpty);
      expect(splitGenres(null), isEmpty);
    });
  });

  group('ID3v2 round trip', () {
    test('writes and reads back every field', () async {
      final file = File('${temp.path}/song.mp3');
      await file.writeAsBytes(fakeMp3());

      const artwork = <int>[0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4];
      TagIO.write(
        file,
        const AudioTags(
          title: 'Evening light',
          artist: 'Sayuri Ensemble',
          albumArtist: 'Sayuri Ensemble',
          album: 'Quiet rooms',
          genre: 'Ambient',
          year: 2024,
          trackNumber: 3,
          discNumber: 1,
          replayGainTrack: -6.5,
          replayGainAlbum: -5.0,
        ),
        artwork: Uint8List.fromList(artwork),
        artworkMime: 'image/jpeg',
      );

      final tags = TagIO.read(file);
      expect(tags.title, 'Evening light');
      expect(tags.artist, 'Sayuri Ensemble');
      expect(tags.albumArtist, 'Sayuri Ensemble');
      expect(tags.album, 'Quiet rooms');
      expect(tags.genre, 'Ambient');
      expect(tags.year, 2024);
      expect(tags.trackNumber, 3);
      expect(tags.discNumber, 1);
      expect(tags.replayGainTrack, -6.5);
      expect(tags.replayGainAlbum, -5.0);
      expect(tags.artwork, isNotNull);
      expect(tags.artwork!.take(3).toList(), [0xFF, 0xD8, 0xFF]);
      expect(tags.artworkMime, 'image/jpeg');
      expect(tags.container, startsWith('ID3v2.'));
    });

    test('keeps the audio payload after the tag', () async {
      final file = File('${temp.path}/song.mp3');
      final audio = fakeMp3();
      await file.writeAsBytes(audio);
      TagIO.write(file, const AudioTags(title: 'T', artist: 'A'));
      final written = await file.readAsBytes();
      expect(written.length, greaterThan(audio.length));
      // The original audio bytes are still present verbatim.
      final joined = String.fromCharCodes(written);
      expect(joined.length, greaterThanOrEqualTo(audio.length));
      expect(written.sublist(written.length - audio.length), audio);
    });

    test('replaces an existing tag instead of stacking them', () async {
      final file = File('${temp.path}/song.mp3');
      await file.writeAsBytes(fakeMp3());
      TagIO.write(file, const AudioTags(title: 'First', artist: 'A'));
      TagIO.write(file, const AudioTags(title: 'Second', artist: 'B'));
      final tags = TagIO.read(file);
      expect(tags.title, 'Second');
      expect(tags.artist, 'B');
      final bytes = await file.readAsBytes();
      // Only one ID3 header at the start of the file.
      expect(String.fromCharCodes(bytes.take(3)), 'ID3');
      expect(String.fromCharCodes(bytes.skip(3).take(3)), isNot('ID3'));
    });

    test('reads ID3v1 tags when there is no ID3v2 header', () async {
      final bytes = Uint8List(4096);
      final tag = Uint8List(128);
      tag.setAll(0, 'TAG'.codeUnits);
      void write(int offset, int size, String value) {
        final encoded = value.codeUnits.take(size).toList();
        tag.setAll(offset, encoded);
      }

      write(3, 30, 'Lost track');
      write(33, 30, 'Lost artist');
      write(63, 30, 'Lost album');
      write(93, 4, '1999');
      tag[125] = 0;
      tag[126] = 7;
      bytes.setAll(bytes.length - 128, tag);
      final file = File('${temp.path}/v1.mp3');
      await file.writeAsBytes(bytes);

      final tags = TagIO.read(file);
      expect(tags.title, 'Lost track');
      expect(tags.artist, 'Lost artist');
      expect(tags.album, 'Lost album');
      expect(tags.year, 1999);
      expect(tags.trackNumber, 7);
    });

    test('refuses to write unsupported containers', () async {
      final file = File('${temp.path}/song.flac');
      await file.writeAsBytes('fLaC'.codeUnits);
      expect(
        () => TagIO.write(file, const AudioTags(title: 'T')),
        throwsA(isA<TagWriteException>()),
      );
      final contents = await file.readAsBytes();
      expect(String.fromCharCodes(contents), 'fLaC');
    });
  });

  test('reading off the UI isolate returns the same tags', () async {
    final file = File('${temp.path}/worker.mp3');
    await file.writeAsBytes(fakeMp3());
    TagIO.write(
      file,
      const AudioTags(title: 'Worker', artist: 'Sayuri Ensemble', album: 'Quiet rooms'),
      artwork: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 9, 9, 9]),
      artworkMime: 'image/jpeg',
    );

    final sync = TagIO.read(file);
    final worker = await readTagsOffThread(file.path);
    expect(worker.title, sync.title);
    expect(worker.artist, sync.artist);
    expect(worker.album, sync.album);
    expect(worker.artwork, sync.artwork);
  });
}
