import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sayuri/features/albums/presentation/album_detail_page.dart';
import 'package:sayuri/features/artists/presentation/artist_detail_page.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/tags/data/metadata_providers.dart';

const _song = Song(
  id: 1,
  path: '/music/aurora/runaway.flac',
  title: 'Runaway',
  artist: 'Aurora',
  album: 'All My Demons',
  duration: Duration(seconds: 240),
);

/// The artist page reads the player (and therefore the database) while it
/// builds, so the container carries the same real dependencies the smoke test
/// uses instead of a fake player.
Future<ProviderContainer> _artistContainer({
  required Override artistInfo,
}) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final database = SayuriDatabase.memory();
  addTearDown(database.close);
  final container = ProviderContainer(overrides: [
    sharedPreferencesProvider.overrideWithValue(preferences),
    databaseProvider.overrideWithValue(database),
    allSongsProvider.overrideWith((ref) async => const [_song]),
    allAlbumsProvider.overrideWith((ref) async => const <Album>[]),
    artistInfo,
  ]);
  return container;
}

/// PlayerController keeps a 250 ms ticker alive, so the container has to be
/// disposed inside the test body for the test binding's timer check to pass.
Future<void> _disposePage(
  WidgetTester tester,
  ProviderContainer container,
) async {
  await tester.pumpWidget(const SizedBox());
  container.dispose();
}

void main() {
  group('header portrait (G10)', () {
    test('accepts an absolute portrait URL', () {
      expect(
        providerPortraitUrl(providerImageUrl: 'https://img/600.jpg'),
        'https://img/600.jpg',
      );
      expect(
        providerPortraitUrl(
          providerImageUrl: '  https://lastfm/large.png  ',
        ),
        'https://lastfm/large.png',
      );
    });

    test('rejects blank and non-absolute URLs', () {
      for (final url in [null, '', '   ', 'not a url', '/local/cover.jpg']) {
        expect(providerPortraitUrl(providerImageUrl: url), isNull);
      }
    });
  });

  testWidgets('the artist screen shows, credits and expands the biography',
      (tester) async {
    final bio = 'Aurora Aksnes is a Norwegian singer and songwriter from '
        'Bergen, known for her ethereal vocals and electronic pop. ' * 4;
    final container = await _artistContainer(
      artistInfo: artistInfoProvider.overrideWith(
        (ref, name) async => ArtistInfo(
          bio: bio.trim(),
          bioSource: 'Wikipedia',
        ),
      ),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ArtistDetailPage(name: 'Aurora')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Aurora'), findsWidgets);
    expect(find.text('Biography from Wikipedia'), findsOneWidget);
    expect(find.text('Read more'), findsOneWidget);

    final biography = find.text(bio.trim());
    expect(tester.widget<Text>(biography).maxLines, 3);

    await tester.tap(find.text('Read more'));
    await tester.pumpAndSettle();

    expect(tester.widget<Text>(biography).maxLines, isNull);
    expect(find.text('Show less'), findsOneWidget);

    await _disposePage(tester, container);
  });

  testWidgets('the artist screen renders without any online metadata',
      (tester) async {
    final container = await _artistContainer(
      artistInfo:
          artistInfoProvider.overrideWith((ref, name) async => ArtistInfo.none),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ArtistDetailPage(name: 'Aurora')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Runaway'), findsOneWidget);
    expect(find.text('Read more'), findsNothing);
    expect(find.textContaining('Biography from'), findsNothing);

    await _disposePage(tester, container);
  });

  testWidgets('a short biography shows its source without a toggle',
      (tester) async {
    final container = await _artistContainer(
      artistInfo: artistInfoProvider.overrideWith(
        (ref, name) async => const ArtistInfo(
          bio: 'A Norwegian singer.',
          bioSource: 'Last.fm',
        ),
      ),
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: ArtistDetailPage(name: 'Aurora')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('A Norwegian singer.'), findsOneWidget);
    expect(find.text('Biography from Last.fm'), findsOneWidget);
    expect(find.text('Read more'), findsNothing);

    await _disposePage(tester, container);
  });
}
