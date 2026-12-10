import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/settings/data/widget_specs.dart';
import 'package:sayuri/features/settings/presentation/widgets_preview_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('WidgetsPreviewPage renders all 7 distinct widget styles from shared spec',
      (tester) async {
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
          home: WidgetsPreviewPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(sayuriWidgetSpecs.length, 7);
    expect(sayuriWidgetSpecs.map((s) => s.id).toSet().length, 7);

    final listView = find.byType(ListView);
    for (final spec in sayuriWidgetSpecs) {
      final header = find.text('${spec.name} · ${spec.sizeLabel}');
      await tester.scrollUntilVisible(header, 250, scrollable: find.descendant(of: listView, matching: find.byType(Scrollable)));
      expect(header, findsOneWidget);
    }
  });
}
