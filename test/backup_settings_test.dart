import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/settings/presentation/backup_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BackupSettingsBody renders Oto sections and toggles automatic backups',
      (tester) async {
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
          home: Scaffold(body: BackupSettingsBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Backup & restore'), findsOneWidget);
    expect(find.text('MANUAL'), findsOneWidget);
    expect(find.text('Create backup'), findsOneWidget);
    expect(find.text('Restore from backup'), findsOneWidget);
    expect(find.text('AUTOMATIC'), findsOneWidget);
    expect(find.text('Automatic backups'), findsOneWidget);
    expect(find.text('Backup frequency'), findsOneWidget);
    expect(find.text('Backup folder'), findsOneWidget);

    // Enable automatic backups -> sets backupInterval to daily.
    await tester.ensureVisible(find.text('Automatic backups'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Automatic backups'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).backupInterval, 'daily');

    // Open Backup frequency sheet and pick Weekly.
    await tester.ensureVisible(find.text('Backup frequency'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Backup frequency'));
    await tester.pumpAndSettle();
    expect(find.text('Weekly'), findsOneWidget);
    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).backupInterval, 'weekly');
  });
}
