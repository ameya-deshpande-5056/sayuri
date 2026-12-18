import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/settings/presentation/audio_settings_section.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('AudioSettingsBody renders Oto sections and opens sheets/dialogs', (tester) async {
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
          home: Scaffold(body: AudioSettingsBody()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Audio'), findsOneWidget);
    expect(find.text('PLAYBACK'), findsOneWidget);
    expect(find.text('Fade music on play / pause'), findsOneWidget);
    expect(find.text('Crossfade'), findsOneWidget);
    expect(find.text('Equalizer'), findsOneWidget);

    // Scroll to ENGINE and open EQ Band Count sheet.
    await tester.scrollUntilVisible(find.text('EQ Band Count'), 200);
    await tester.ensureVisible(find.text('EQ Band Count'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EQ Band Count'));
    await tester.pumpAndSettle();
    expect(find.text('16 Bands'), findsOneWidget);
    await tester.tap(find.text('16 Bands'));
    await tester.pumpAndSettle();
    expect(container.read(settingsProvider).equalizerBands, 16);

    // Scroll to REPLAYGAIN, select Track mode, then open ReplayGain preamp dialog.
    await tester.scrollUntilVisible(find.text('ReplayGain source mode'), 200);
    await tester.ensureVisible(find.text('ReplayGain source mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ReplayGain source mode'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Track'));
    await tester.pumpAndSettle();
    expect(
      container.read(settingsProvider).replayGainMode,
      ReplayGainMode.track,
    );

    await tester.ensureVisible(find.text('ReplayGain preamp'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ReplayGain preamp'));
    await tester.pumpAndSettle();
    expect(find.text('With ReplayGain tags'), findsOneWidget);
    expect(find.text('Without ReplayGain tags'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
  });
}
