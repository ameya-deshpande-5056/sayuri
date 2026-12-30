import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/native_media_session.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _dispatchProvider =
    Provider<Future<void> Function(String, Object?)>((ref) {
  return (action, arg) => handleNativePlaybackCommand(ref, action, arg);
});

void main() {
  Future<(ProviderContainer, SayuriDatabase)> makeContainer() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });
    return (container, db);
  }

  test('handleNativePlaybackCommand safely handles all commands on idle player',
      () async {
    final (container, _) = await makeContainer();
    final dispatch = container.read(_dispatchProvider);

    // Every transport / focus / headset action should complete without throwing
    // even when no song is loaded.
    for (final action in [
      'play',
      'pause',
      'toggle',
      'next',
      'previous',
      'favorite',
      'headsetConnected',
      'audioBecomingNoisy',
      'audioFocusLost',
      'audioFocusLostTransient',
      'audioFocusDuck',
      'audioFocusGain',
      'unknownAction',
      '',
    ]) {
      await dispatch(action, null);
    }

    final state = container.read(playerControllerProvider);
    expect(state.hasSong, isFalse);
    expect(state.playing, isFalse);
  });

  test('handleNativePlaybackCommand handles seek on idle player', () async {
    final (container, _) = await makeContainer();
    final dispatch = container.read(_dispatchProvider);

    await dispatch('seek', 12345);
    expect(
      container.read(playerControllerProvider).position,
      const Duration(milliseconds: 12345),
    );
  });

  test('handleNativePlaybackCommand ignores empty handoff payloads', () async {
    final (container, _) = await makeContainer();
    final dispatch = container.read(_dispatchProvider);

    await dispatch('handoff', null);
    await dispatch('handoff', {'path': ''});
    expect(container.read(playerControllerProvider).hasSong, isFalse);
  });

  test('handleNativePlaybackCommand playId ignores unknown song ids', () async {
    final (container, _) = await makeContainer();
    final dispatch = container.read(_dispatchProvider);

    await dispatch('playId', '99999');
    expect(container.read(playerControllerProvider).hasSong, isFalse);
  });
}
