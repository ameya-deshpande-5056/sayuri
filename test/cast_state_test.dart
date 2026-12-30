import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/cast/data/cast_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('CastState copyWith updates and clears fields properly', () {
    const initial = CastState();
    expect(initial.devices, isEmpty);
    expect(initial.connected, isNull);
    expect(initial.casting, isFalse);
    expect(initial.remotePlaying, isFalse);
    expect(initial.error, isNull);

    final updated = initial.copyWith(
      casting: true,
      remotePlaying: true,
      error: 'boom',
    );
    expect(updated.casting, isTrue);
    expect(updated.remotePlaying, isTrue);
    expect(updated.error, 'boom');

    final cleared = updated.copyWith(
      casting: false,
      clearConnected: true,
      clearError: true,
    );
    expect(cleared.casting, isFalse);
    expect(cleared.connected, isNull);
    expect(cleared.error, isNull);
  });

  test('CastController stays inert on desktop hosts and guards methods',
      () async {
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

    final controller = container.read(castControllerProvider.notifier);
    expect(controller.isSupported, isFalse);
    expect(container.read(castControllerProvider).casting, isFalse);

    // Calling toggle/seek/castCurrent when not casting or empty must be safe no-ops.
    await controller.toggle();
    await controller.seek(const Duration(seconds: 10));
    await controller.castCurrent();
    expect(container.read(castControllerProvider).casting, isFalse);
  });
}
