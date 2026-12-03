import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/settings/app_settings.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Proves the crossfade is a true dual-deck overlap: two real decoders play at
/// the same time while the outgoing deck fades out.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  testWidgets(
    'two decks overlap during a crossfade and the queue advances',
    (tester) async {
      final directory = Directory.systemTemp.createTempSync('sayuri_fade');
      addTearDown(() => directory.deleteSync(recursive: true));
      final first = File('${directory.path}/first.ogg');
      final second = File('${directory.path}/second.ogg');
      for (final (file, frequency) in [(first, '440'), (second, '880')]) {
        final encode = Process.runSync('ffmpeg', [
          '-nostdin',
          '-loglevel',
          'error',
          '-y',
          '-f',
          'lavfi',
          '-i',
          'sine=frequency=$frequency:duration=5',
          '-c:a',
          'libvorbis',
          file.path,
        ]);
        expect(encode.exitCode, 0, reason: '${encode.stderr}');
      }

      SharedPreferences.setMockInitialValues({});
      final preferences = await SharedPreferences.getInstance();
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      final container = ProviderContainer(overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        databaseProvider.overrideWithValue(database),
      ]);
      addTearDown(container.dispose);

      container.read(settingsProvider.notifier).update(
            (settings) => settings.copyWith(
              engine: PlaybackEngine.ffmpeg,
              crossfadeMs: 1500,
            ),
          );

      final songs = <Song>[
        await _song(database, first, 'First'),
        await _song(database, second, 'Second'),
      ];
      final controller = container.read(playerControllerProvider.notifier);
      await controller.playQueue(songs);

      var overlapped = false;
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (controller.crossfadeActive) {
          overlapped = true;
          final out = controller.crossfadeOutPosition!;
          final into = controller.crossfadeInPosition!;
          expect(out, greaterThan(Duration.zero));
          expect(into, greaterThan(Duration.zero));
          break;
        }
      }
      expect(overlapped, isTrue,
          reason: 'both decks must play during the fade window');

      // After the fade the second track is current and playback continues.
      for (var i = 0; i < 60; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!controller.crossfadeActive &&
            container.read(playerControllerProvider).current?.title ==
                'Second') {
          break;
        }
      }
      final state = container.read(playerControllerProvider);
      expect(state.current?.title, 'Second');
      expect(state.crossfading, isFalse);
      expect(state.playing, isTrue);
      await controller.pause();
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}

Future<Song> _song(SayuriDatabase database, File file, String title) async {
  final id = await database.upsertSong(
    SongDraft(
      path: file.path,
      title: title,
      duration: const Duration(seconds: 5),
      format: 'ogg',
    ),
  );
  return Song(
    id: id,
    path: file.path,
    title: title,
    duration: const Duration(seconds: 5),
    format: 'ogg',
  );
}
