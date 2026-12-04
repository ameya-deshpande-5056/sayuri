import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/features/share/data/share_service.dart';
import 'package:share_plus/share_plus.dart';

void main() {
  late List<ShareParams> shared;
  late ShareService service;

  setUp(() {
    shared = [];
    final container = ProviderContainer(overrides: [
      shareLauncherProvider.overrideWithValue((params) async {
        shared.add(params);
      }),
    ]);
    addTearDown(container.dispose);
    service = container.read(shareServiceProvider);
  });

  test('shares the song file itself with a readable label', () async {
    final song = Song(
      id: 1,
      path: '/music/Artist/Album/01 Song.flac',
      title: 'Song',
      artist: 'Artist',
      album: 'Album',
      duration: const Duration(minutes: 3),
    );

    await service.songFile(song);

    final params = shared.single;
    expect(params.files, hasLength(1));
    expect(params.files!.single.path, song.path);
    expect(params.files!.single.mimeType, 'audio/*');
    expect(params.text, 'Song — Artist');
    expect(params.subject, 'Song');
  });

  test('writes the playlist to a shareable file with its contents intact',
      () async {
    await service.playlistFile(
      name: 'Road/Trip',
      contents: '#EXTM3U\n/music/a.mp3\n/music/b.mp3\n',
    );

    final params = shared.single;
    expect(params.files, hasLength(1));
    final file = File(params.files!.single.path);
    addTearDown(() async {
      if (await file.parent.exists()) await file.parent.delete(recursive: true);
    });
    expect(await file.exists(), isTrue);
    expect(await file.readAsString(),
        '#EXTM3U\n/music/a.mp3\n/music/b.mp3\n');
    // The slash in the playlist name must not become a directory.
    expect(file.path, endsWith('Road_Trip.m3u8'));
    expect(params.files!.single.mimeType, 'audio/x-mpegurl');
  });

  test('shares plain text, such as lyrics', () async {
    await service.text('[00:01.00] Hello', subject: 'Lyrics');

    expect(shared.single.text, '[00:01.00] Hello');
    expect(shared.single.subject, 'Lyrics');
    expect(shared.single.files, isNull);
  });
}
