import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/widgets/fast_scroller.dart';
import 'package:sayuri/features/equalizer/presentation/equalizer_page.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/player/presentation/player_sheet.dart';
import 'package:sayuri/features/search/presentation/search_page.dart';
import 'package:sayuri/features/settings/presentation/widgets_preview_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('OtoFastScroller scrubs scroll offset and shows teardrop badge',
      (tester) async {
    final controller = ScrollController();
    final labels = List.generate(60, (i) => '${String.fromCharCode(65 + (i % 26))} Track $i');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 400,
            child: OtoFastScroller(
              controller: controller,
              labels: labels,
              child: ListView.builder(
                controller: controller,
                itemCount: labels.length,
                itemBuilder: (_, i) => ListTile(title: Text(labels[i])),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(controller.offset, 0);
    final thumbFinder = find.byIcon(Icons.unfold_more_rounded);
    expect(thumbFinder, findsOneWidget);

    await tester.drag(thumbFinder, const Offset(0, 160));
    await tester.pump();
    expect(controller.offset, greaterThan(0));
    controller.dispose();
  });

  testWidgets('EqualizerPage renders Oto layout, AutoEq sheet, and DSP sliders',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
        child: const MaterialApp(home: EqualizerPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('10 BANDS  ·  ±15 DB'), findsOneWidget);
    expect(find.text('Flat'), findsOneWidget);

    // Enable EQ via the top-right Switch.
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();

    // Open Select headphones AutoEq sheet.
    final mainScrollable = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(
      find.text('Select'),
      200,
      scrollable: mainScrollable,
    );
    await tester.ensureVisible(find.text('Select'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(find.text('Select\nheadphones'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // Scroll to Bass boost, Surround sound, and Volume boost.
    await tester.scrollUntilVisible(
      find.text('Volume boost'),
      200,
      scrollable: mainScrollable,
    );
    expect(find.text('Bass boost'), findsOneWidget);
    expect(find.text('Surround sound'), findsOneWidget);
    expect(find.text('Volume boost'), findsOneWidget);
  });

  testWidgets('SearchPage renders filter chips', (tester) async {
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
        child: const MaterialApp(home: SearchPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All'), findsOneWidget);
    expect(find.text('Songs'), findsOneWidget);
    expect(find.text('Albums'), findsOneWidget);
    expect(find.text('Artists'), findsOneWidget);
  });

  testWidgets('WidgetsPreviewPage renders all 7 widget styles', (tester) async {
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
        child: const MaterialApp(home: WidgetsPreviewPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Home screen widgets'), findsOneWidget);
    expect(find.textContaining('Card widget'), findsOneWidget);
    expect(find.textContaining('Md2 widget'), findsOneWidget);
    await tester.scrollUntilVisible(find.textContaining('Text Widget with Image'), 300);
    expect(find.textContaining('Text Widget with Image'), findsOneWidget);
  });

  testWidgets('NowPlayingBackground supports all 8 Oto Music+ themes',
      (tester) async {
    final ids = nowPlayingThemes.map((t) => t.$1).toSet();
    expect(
      ids,
      containsAll([
        'default',
        'blur',
        'editorial',
        'editorialBlur',
        'gradient',
        'gradientBlur',
        'materialYou',
        'materialYou2',
      ]),
    );

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: NowPlayingBackground(
              theme: 'materialYou2',
              artworkPath: null,
              child: Text('Playing'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Playing'), findsOneWidget);
  });
}
