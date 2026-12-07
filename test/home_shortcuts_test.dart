import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/shortcut_categories.dart';
import 'package:sayuri/core/theme/app_theme.dart';
import 'package:sayuri/features/home/presentation/home_page.dart';

void main() {
  testWidgets('HomeShortcutSection renders two categories and taps a shortcut',
      (tester) async {
    final tapped = <HomeShortcut>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSayuriTheme(
          settings: AppSettings(),
          dynamicScheme: null,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: HomeShortcutSection(
            categories: const [
              ShortcutCategory(
                id: 'a',
                name: 'Morning',
                shortcuts: [HomeShortcut.shuffle, HomeShortcut.stats],
              ),
              ShortcutCategory(
                id: 'b',
                name: 'Evening',
                shortcuts: [HomeShortcut.forgotten],
              ),
            ],
            onSelected: tapped.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Both categories draw their own header and row.
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Evening'), findsOneWidget);
    expect(find.text('Shuffle all'), findsOneWidget);
    expect(find.text('Forgotten'), findsOneWidget);

    await tester.tap(find.text('Listening stats'));
    await tester.pumpAndSettle();
    expect(tapped, [HomeShortcut.stats]);

    // The second category's row is live too, not just the first.
    await tester.tap(find.text('Forgotten'));
    await tester.pumpAndSettle();
    expect(tapped, [HomeShortcut.stats, HomeShortcut.forgotten]);
  });

  testWidgets('HomeShortcutSection hides an empty category', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildSayuriTheme(
          settings: AppSettings(),
          dynamicScheme: null,
          brightness: Brightness.light,
        ),
        home: Scaffold(
          body: HomeShortcutSection(
            categories: const [
              ShortcutCategory(
                id: 'empty',
                name: 'Nothing pinned',
                shortcuts: [],
              ),
              ShortcutCategory(
                id: 'a',
                name: 'Morning',
                shortcuts: [HomeShortcut.shuffle],
              ),
            ],
            onSelected: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Nothing pinned'), findsNothing);
    expect(find.text('Morning'), findsOneWidget);
  });
}
