import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/settings/presentation/images_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ImagesSettingsBody renders Oto sections and updates toggles', (tester) async {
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
          home: Scaffold(body: ImagesSettingsBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Images'), findsOneWidget);
    expect(find.text('STORAGE'), findsOneWidget);
    expect(find.text('Cache images'), findsOneWidget);
    expect(find.text('METADATA'), findsOneWidget);
    expect(find.text('Use MediaStore provided artwork'), findsOneWidget);
    expect(find.text('Auto download metadata'), findsOneWidget);

    // Open Auto download metadata sheet and pick "Only Wifi".
    await tester.tap(find.text('Auto download metadata'));
    await tester.pumpAndSettle();
    expect(find.text('Only Wifi'), findsOneWidget);
    await tester.tap(find.text('Only Wifi'));
    await tester.pumpAndSettle();

    expect(
      container.read(settingsProvider).metadataDownloadMode,
      MetadataDownloadMode.onlyWifi,
    );

    // Scroll to LOCKSCREEN section and toggle Blur album cover.
    await tester.scrollUntilVisible(find.text('LOCKSCREEN'), 200);
    expect(find.text('LOCKSCREEN'), findsOneWidget);
    await tester.ensureVisible(find.text('Blur album cover'));
    await tester.pumpAndSettle();
    expect(find.text('Lockscreen album art'), findsOneWidget);
    expect(find.text('Blur album cover'), findsOneWidget);

    await tester.tap(find.text('Blur album cover'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).lockscreenBlur, isTrue);
  });
}
