import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';
import 'package:sayuri/features/tags/presentation/tag_editor_page.dart';

/// A real 1x1 PNG, so image decoding succeeds if the widget tree renders it.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

Uint8List fakeMp3() {
  final bytes = Uint8List(2048);
  for (var i = 0; i < bytes.length; i++) {
    bytes[i] = i % 251;
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late SayuriDatabase database;
  late SharedPreferences preferences;
  late File songFile;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = await SharedPreferences.getInstance();
    database = SayuriDatabase.memory();
    temp = await Directory.systemTemp.createTemp('sayuri-artwork');
    songFile = File('${temp.path}/song.mp3');
    await songFile.writeAsBytes(fakeMp3());
  });

  tearDown(() async {
    await database.close();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  testWidgets('picked artwork fills the cover field and is written to the file',
      (tester) async {
    final id = await database.upsertSong(
      SongDraft(
        path: songFile.path,
        title: 'Song',
        artist: 'Artist',
        albumArtist: 'Artist',
        album: 'Album',
        genre: 'Rock',
        trackNumber: 1,
        duration: const Duration(minutes: 3),
        sizeBytes: fakeMp3().length,
        format: 'mp3',
      ),
    );

    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      tagArtworkPickerProvider.overrideWithValue(
        () async => (bytes: tinyPng, name: 'cover.png'),
      ),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: TagEditorPage(songId: id)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Choose image'), findsOneWidget);
    await tester.tap(find.text('Choose image'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Artwork loaded from cover.png'), findsOneWidget);
    // The cover field now renders the picked bytes.
    expect(find.byType(Image), findsWidgets);

    await tester.tap(find.byTooltip('Save tags'));
    await tester.pumpAndSettle();

    expect(find.text('Tags written to disk'), findsOneWidget);
    final written = TagIO.read(songFile);
    expect(written.artwork, equals(tinyPng));
    expect(written.artworkMime, 'image/png');
  });

  testWidgets('cancelling the picker leaves the cover untouched',
      (tester) async {
    final id = await database.upsertSong(
      SongDraft(
        path: songFile.path,
        title: 'Song',
        artist: 'Artist',
        albumArtist: 'Artist',
        album: 'Album',
        genre: 'Rock',
        trackNumber: 1,
        duration: const Duration(minutes: 3),
        sizeBytes: fakeMp3().length,
        format: 'mp3',
      ),
    );

    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      databaseProvider.overrideWithValue(database),
      tagArtworkPickerProvider.overrideWithValue(() async => null),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(home: TagEditorPage(songId: id)),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Choose image'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Artwork loaded'), findsNothing);

    await tester.tap(find.byTooltip('Save tags'));
    await tester.pumpAndSettle();

    expect(find.text('Tags written to disk'), findsOneWidget);
    expect(TagIO.read(songFile).artwork, isNull);
  });
}
