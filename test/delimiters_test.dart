import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/widgets/delimiter_picker.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/player/data/player_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('splitArtists keeps stylized & and / artist names intact by default and supports escapes', () {
    expect(splitArtists('+a/Alfakyun.'), ['+a/Alfakyun.']);
    expect(splitArtists('AC/DC'), ['AC/DC']);
    expect(splitArtists('MYTH&ROID'), ['MYTH&ROID']);
    expect(splitArtists('Myth & Roid'), ['Myth & Roid']);
    expect(splitArtists('Simon & Garfunkel, Nirvana'), ['Simon & Garfunkel', 'Nirvana']);
    expect(
      splitArtists('MYTH&ROID', delimiters: const TagDelimiters(artists: ',;/&')),
      ['MYTH&ROID'],
    );
    expect(
      splitArtists(r'Myth \& Roid, Guest', delimiters: const TagDelimiters(artists: ',;/&')),
      ['Myth & Roid', 'Guest'],
    );
  });

  test('splitArtists splits multi-artist tags on custom delimiters and preserves escapes', () {
    const slashDelimiters = TagDelimiters(artists: ',;/&');
    expect(splitArtists('Artist A, Artist B; Artist C'), ['Artist A', 'Artist B', 'Artist C']);
    expect(splitArtists('Artist A/Artist B', delimiters: slashDelimiters), ['Artist A', 'Artist B']);
    expect(splitArtists('Artist A, Artist B & Artist C', delimiters: slashDelimiters), ['Artist A', 'Artist B', 'Artist C']);
    expect(splitArtists(r'AC\/DC, Guest', delimiters: slashDelimiters), ['AC/DC', 'Guest']);
  });

  test('artist & genre delimiters flow through DB queries and Riverpod providers', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await db.upsertSongs([
      const SongDraft(
        path: '/music/1.flac',
        title: 'Collab',
        artist: 'Ado, Vaundy',
        genre: 'J-Pop;rock',
      ),
      const SongDraft(
        path: '/music/2.flac',
        title: 'Solo',
        artist: 'Ado',
        genre: 'Rock, Anime',
      ),
    ]);

    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      databaseProvider.overrideWithValue(db),
    ]);
    addTearDown(container.dispose);

    final artists = await container.read(allArtistsProvider.future);
    expect(artists.map((a) => a.name).toSet(), {'Ado', 'Vaundy'});
    expect(artists.firstWhere((a) => a.name == 'Ado').songCount, 2);

    final vaundySongs = await container.read(artistSongsProvider('Vaundy').future);
    expect(vaundySongs.map((s) => s.title), ['Collab']);

    final genres = await container.read(allGenresProvider.future);
    expect(genres.map((g) => g.name.toLowerCase()).toSet(), {'j-pop', 'rock', 'anime'});
    expect(genres.firstWhere((g) => g.name.toLowerCase() == 'rock').songCount, 2);

    final rockSongs = await container.read(genreSongsProvider('rock').future);
    expect(rockSongs.length, 2);
  });

  testWidgets('openArtistPicker shows Select artist dialog for multi-artist tags',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) => Scaffold(
              body: ElevatedButton(
                onPressed: () => openArtistPicker(
                  context,
                  ref,
                  'Artist One, Artist Two',
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Select artist'), findsOneWidget);
    expect(find.text('Artist One'), findsOneWidget);
    expect(find.text('Artist Two'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
