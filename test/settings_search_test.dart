import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/core/theme/app_theme.dart';
import 'package:sayuri/features/settings/presentation/settings_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('settings search finds the theme editor', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildSayuriTheme(
            settings: AppSettings(),
            dynamicScheme: null,
            brightness: Brightness.light,
          ),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'theme editor');
    await tester.pumpAndSettle();

    expect(find.text('Theme editor'), findsOneWidget);
    expect(
      find.textContaining('Live preview of palette, contrast and layout'),
      findsOneWidget,
    );
  });

  testWidgets('settings search finds the tonal variant and contrast entries',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
    ]);
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: buildSayuriTheme(
            settings: AppSettings(),
            dynamicScheme: null,
            brightness: Brightness.light,
          ),
          home: const SettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Search settings'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'contrast');
    await tester.pumpAndSettle();

    expect(find.text('Contrast level'), findsOneWidget);
  });
}
