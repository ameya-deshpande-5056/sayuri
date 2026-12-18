import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/settings/presentation/playlists_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PlaylistsSettingsBody renders Oto rows and updates intervals', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: PlaylistsSettingsBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Playlists'), findsOneWidget);
    expect(find.text('Playlist export path'), findsOneWidget);
    expect(find.text('Not set'), findsOneWidget);
    expect(find.text('Last added playlist interval'), findsOneWidget);
    expect(find.text('Recently played playlist interval'), findsOneWidget);
    expect(find.text('This month'), findsNWidgets(2));

    // Open Last added playlist interval sheet and pick "Past three months".
    await tester.tap(find.text('Last added playlist interval'));
    await tester.pumpAndSettle();
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Past three months'), findsOneWidget);
    await tester.tap(find.text('Past three months'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsProvider).recentlyAddedCutoff,
      LibraryCutOff.pastThreeMonths,
    );

    // Open Recently played playlist interval sheet and pick "Past year".
    await tester.tap(find.text('Recently played playlist interval'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Past year'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsProvider).recentlyPlayedCutoff,
      LibraryCutOff.pastYear,
    );
  });
}
