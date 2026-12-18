import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/settings/presentation/library_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('splitArtists respects artistWords and multipleArtists toggle', () {
    const withWords = TagDelimiters(
      artists: ';/&,',
      artistWords: ['feat.', 'ft.'],
    );
    expect(
      splitArtists('Ado feat. Vaundy ft. Kenshi', delimiters: withWords),
      ['Ado', 'Vaundy', 'Kenshi'],
    );
    expect(
      splitArtists('Alex & Sam', delimiters: withWords),
      ['Alex', 'Sam'],
    );

    const disabled = TagDelimiters(
      artists: ';/&,',
      artistWords: ['feat.'],
      multipleArtists: false,
    );
    expect(
      splitArtists('Ado feat. Vaundy, Kenshi', delimiters: disabled),
      ['Ado feat. Vaundy, Kenshi'],
    );

    const genresDisabled = TagDelimiters(
      genres: ';/&,',
      multipleGenres: false,
    );
    expect(
      splitGenres('anime, j-pop', delimiters: genresDisabled),
      ['anime, j-pop'],
    );
  });

  test('splitWithSeparators returns segments and separators for preview', () {
    final segments = splitWithSeparators(
      'Vishal & Shekhar, Shreya Ghoshal, Amanat Ali, Vishal Dadlani, Raja Hasan',
      tokens: const [';', '/', '&', ','],
    );
    expect(segments.length, 6);
    expect(segments[0].text, 'Vishal');
    expect(segments[0].separator, '&');
    expect(segments[1].text, 'Shekhar');
    expect(segments[1].separator, ',');
    expect(segments.last.text, 'Raja Hasan');
    expect(segments.last.separator, isNull);
  });

  testWidgets('LibrarySettingsBody renders Oto sections and opens bottom sheets', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    addTearDown(db.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          databaseProvider.overrideWithValue(db),
        ],
        child: const MaterialApp(
          home: Scaffold(body: LibrarySettingsBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Library'), findsOneWidget);
    expect(find.text('MULTIPLE ARTISTS'), findsOneWidget);
    expect(find.text('Multiple artists support'), findsOneWidget);
    expect(find.text('Symbols to split artists'), findsOneWidget);
    expect(find.text('Always navigate to first artist'), findsOneWidget);
    expect(find.text('MULTIPLE GENRES'), findsOneWidget);
    expect(find.text('Multiple genres support'), findsOneWidget);
    expect(find.text('Symbols to split genres'), findsOneWidget);

    // Open "Symbols to split artists" sheet.
    await tester.tap(find.text('Symbols to split artists'));
    await tester.pumpAndSettle();
    expect(find.text('Where do we split?'), findsOneWidget);
    expect(find.text('6 ARTISTS'), findsOneWidget);
    expect(find.text('SYMBOLS'), findsOneWidget);
    expect(find.text('WORDS'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Open "Symbols to split genres" sheet.
    await tester.tap(find.text('Symbols to split genres'));
    await tester.pumpAndSettle();
    expect(find.text('Where do we split?'), findsOneWidget);
    expect(find.text('5 GENRES'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Scroll to FILTER section and open "Blacklist" -> "Hidden folders" sheet.
    await tester.scrollUntilVisible(find.text('Duration range'), 200);
    expect(find.text('FILTER'), findsOneWidget);
    expect(find.text('Blacklist'), findsOneWidget);
    expect(find.text('Duration range'), findsOneWidget);
    await tester.tap(find.text('Blacklist'));
    await tester.pumpAndSettle();
    expect(find.text('Hidden folders'), findsOneWidget);
    expect(find.text('Choose folder'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });
}
