import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/settings/shortcut_categories.dart';
import 'package:sayuri/core/theme/app_theme.dart';
import 'package:sayuri/features/settings/presentation/shortcut_categories_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('shortcut categories (G14)', () {
    test('the default feed has one category of playable shortcuts', () {
      final settings = AppSettings();
      expect(settings.shortcutCategories, hasLength(1));
      expect(settings.shortcutCategories.single.name, 'Shortcuts');
      expect(settings.shortcutCategories.single.shortcuts, [
        HomeShortcut.shuffle,
        HomeShortcut.favorites,
        HomeShortcut.mostPlayed,
        HomeShortcut.stats,
      ]);
    });

    test('round-trips category names, order and shortcuts through JSON', () {
      final settings = AppSettings(
        shortcutCategories: const [
          ShortcutCategory(
            id: 'a',
            name: 'Morning',
            shortcuts: [HomeShortcut.recentlyPlayed, HomeShortcut.shuffle],
          ),
          ShortcutCategory(
            id: 'b',
            name: 'Evening',
            shortcuts: [HomeShortcut.forgotten, HomeShortcut.stats],
          ),
        ],
      );
      final restored = AppSettings.fromJson(
        jsonDecode(jsonEncode(settings.toJson())) as Map<String, Object?>,
      );
      expect(restored.shortcutCategories.map((c) => c.name), ['Morning', 'Evening']);
      expect(restored.shortcutCategories.first.shortcuts, [
        HomeShortcut.recentlyPlayed,
        HomeShortcut.shuffle,
      ]);
      expect(restored.shortcutCategories.last.shortcuts, [
        HomeShortcut.forgotten,
        HomeShortcut.stats,
      ]);
    });

    test('the old flat list upgrades into one category', () {
      final restored = AppSettings.fromJson(const {
        'homePinnedShortcuts': ['shuffle', 'unknown', 'stats', 'shuffle'],
      });
      expect(restored.shortcutCategories, hasLength(1));
      expect(restored.shortcutCategories.single.shortcuts, [
        HomeShortcut.shuffle,
        HomeShortcut.stats,
      ]);
    });

    test('an empty old list falls back to the defaults', () {
      final restored = AppSettings.fromJson(const {'homePinnedShortcuts': []});
      expect(restored.shortcutCategories, defaultShortcutCategories);
    });

    test('broken entries and duplicate ids are dropped', () {
      final restored = AppSettings.fromJson(const {
        'shortcutCategories': [
          {'id': 'a', 'name': 'First', 'shortcuts': ['stats', 'bogus']},
          {'id': 'a', 'name': 'Duplicate', 'shortcuts': []},
          {'name': 'Missing id', 'shortcuts': []},
          {'id': 'b', 'name': 'Second', 'shortcuts': 'not a list'},
          'not an object',
        ],
      });
      expect(restored.shortcutCategories.map((c) => c.name), ['First', 'Second']);
      expect(restored.shortcutCategories.first.shortcuts, [HomeShortcut.stats]);
      expect(restored.shortcutCategories.last.shortcuts, isEmpty);
    });

    test('moveItem reorders inside the list and ignores impossible moves', () {
      final items = ['a', 'b', 'c'];
      expect(moveItem(items, 0, 1), ['b', 'a', 'c']);
      expect(moveItem(items, 2, -1), ['a', 'c', 'b']);
      expect(moveItem(items, 0, -1), same(items));
      expect(moveItem(items, 2, 1), same(items));
      expect(moveItem(items, 5, 1), same(items));
    });

    test('a new category never reuses a stored id', () {
      final existing = [
        ShortcutCategory(
          id: newCategoryId(const [], DateTime(2026, 1, 1)),
          name: 'First',
          shortcuts: const [],
        ),
      ];
      final id = newCategoryId(existing, DateTime(2026, 1, 1));
      expect(id, isNot(existing.single.id));
      expect(id, startsWith('category-'));
    });
  });

  group('shortcut category editor (G14)', () {
    late ProviderContainer container;

    Future<void> pumpEditor(WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({
        'sayuri.settings.v1': jsonEncode(const {
          'shortcutCategories': [
            {'id': 'a', 'name': 'Morning', 'shortcuts': ['shuffle', 'stats']},
            {'id': 'b', 'name': 'Evening', 'shortcuts': ['forgotten']},
          ],
        }),
      });
      final preferences = await SharedPreferences.getInstance();
      container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
      ]);
      addTearDown(container.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: buildSayuriTheme(
              settings: container.read(settingsProvider),
              dynamicScheme: null,
              brightness: Brightness.light,
            ),
            home: const ShortcutCategoriesPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows the stored categories in order', (tester) async {
      await pumpEditor(tester);
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('Evening'), findsOneWidget);
      expect(find.text('Shuffle all · Listening stats'), findsOneWidget);
    });

    testWidgets('renames a category and persists it', (tester) async {
      await pumpEditor(tester);
      await tester.tap(find.byTooltip('Edit category').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Sunrise');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final categories = container.read(settingsProvider).shortcutCategories;
      expect(categories.first.name, 'Sunrise');
      expect(categories.map((c) => c.id), ['a', 'b']);
      final raw =
          container.read(sharedPreferencesProvider).getString('sayuri.settings.v1');
      expect(raw, contains('"name":"Sunrise"'));
    });

    testWidgets('adds a category with a shortcut to pick from', (tester) async {
      await pumpEditor(tester);
      await tester.tap(find.text('New category'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Night');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      final categories = container.read(settingsProvider).shortcutCategories;
      expect(categories, hasLength(3));
      expect(categories.last.name, 'Night');
      expect(categories.last.shortcuts, [HomeShortcut.shuffle]);
    });

    testWidgets('moves and deletes a category', (tester) async {
      await pumpEditor(tester);
      await tester.tap(find.byTooltip('Edit category').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move down'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsProvider).shortcutCategories.map((c) => c.id),
        ['b', 'a'],
      );

      await tester.tap(find.byTooltip('Edit category').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(
        container.read(settingsProvider).shortcutCategories.map((c) => c.id),
        ['a'],
      );
      expect(find.text('Morning'), findsOneWidget);
      expect(find.text('Evening'), findsNothing);
    });

    testWidgets('choosing shortcuts keeps the picked order', (tester) async {
      await pumpEditor(tester);
      await tester.tap(find.byTooltip('Edit category').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose shortcuts'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Most played'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save').last);
      await tester.pumpAndSettle();

      expect(
        container.read(settingsProvider).shortcutCategories.last.shortcuts,
        [HomeShortcut.forgotten, HomeShortcut.mostPlayed],
      );
    });
  });
}
