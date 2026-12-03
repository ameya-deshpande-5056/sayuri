import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/router/app_router.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Boots the real router, shell and home feed against an in-memory database.
void main() {
  testWidgets('the app shell starts on Home with an empty library', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = SayuriDatabase.memory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          databaseProvider.overrideWithValue(database),
        ],
        child: MaterialApp.router(
          routerConfig: appRouter,
          theme: ThemeData(useMaterial3: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The empty state proves the library providers ran their queries.
    expect(find.text('Your library is empty'), findsOneWidget);
    expect(find.text('Home'), findsWidgets);
    expect(find.text('Songs'), findsWidgets);

    // The bottom navigation routes to the songs tab.
    await tester.tap(find.text('Songs').last);
    await tester.pumpAndSettle();
    expect(find.text('No songs yet'), findsOneWidget);
  });

  testWidgets('the drawer opens and lists the utility screens', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final database = SayuriDatabase.memory();
    addTearDown(database.close);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(preferences),
          databaseProvider.overrideWithValue(database),
        ],
        child: MaterialApp.router(
          routerConfig: appRouter,
          theme: ThemeData(useMaterial3: true),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('More').first);
    await tester.pumpAndSettle();

    expect(find.text('Equalizer'), findsOneWidget);
    expect(find.text('Listening stats'), findsOneWidget);
    expect(find.text('Backup & restore'), findsOneWidget);
    expect(find.text('About Sayuri'), findsOneWidget);
  });
}
