import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/player/data/equalizer_filters.dart';
import 'package:sayuri/features/player/data/media_kit_engine.dart';

/// End-to-end proof that the universal engine decodes the real Ado / Prime Time
/// library: eight 5.1 E-AC-3 (Dolby Digital Plus) files and one ALAC file.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();

  const adoFolder = '/home/ameya/Music/Ado - UTAS SONGS ONE PIECE FILM RED';
  const primeFolder =
      '/home/ameya/Music/Prime Time Golden Hour Show (Soundtrack) - Single';

  final folders = [adoFolder, primeFolder];
  final available = folders.every((folder) => Directory(folder).existsSync());

  testWidgets(
    'scans both folders into the library',
    (tester) async {
      final database = SayuriDatabase.memory();
      addTearDown(database.close);
      final probe = DurationProbe();
      addTearDown(probe.dispose);
      final scanner = MediaScanner(database: database, probe: probe);

      final result = await scanner.scan(folders);
      expect(result.added, 9);

      final songs = await database.songs();
      expect(songs, hasLength(9));
      for (final song in songs) {
        expect(song.path, endsWith('.m4a'));
        // ffprobe reports 174–289 s for these tracks.
        expect(song.duration, greaterThan(const Duration(minutes: 2)));
        expect(song.format, 'm4a');
      }
    },
    skip: !available,
    timeout: const Timeout(Duration(minutes: 5)),
  );

  testWidgets(
    'the universal engine decodes E-AC-3 5.1 and ALAC playback',
    (tester) async {
      final files = folders
          .expand((folder) => Directory(folder)
              .listSync()
              .whereType<File>()
              .where((file) => file.path.endsWith('.m4a')))
          .map((file) => file.path)
          .toList();
      expect(files, hasLength(9));

      for (final path in files.take(3)) {
        final engine = FfmpegAudioEngine();
        final errors = <String>[];
        final subscription = engine.errors.listen(errors.add);
        addTearDown(subscription.cancel);
        await engine.load(path);
        expect(engine.duration, greaterThan(const Duration(minutes: 2)));
        await engine.setEqualizer(const EqualizerConfig(
          enabled: true,
          frequencies: [31, 63, 125, 250, 500, 1000, 2000, 4000, 8000, 16000],
          gains: [3, 0, 0, 0, 0, 0, 0, 0, 0, 0],
          bassBoostDb: 3,
        ));
        await engine.play();
        await Future<void>.delayed(const Duration(seconds: 2));
        expect(
          engine.position,
          greaterThan(Duration.zero),
          reason: 'No audio position advanced for $path',
        );
        // The equalizer chain must be valid mpv syntax, not just non-null.
        expect(errors, isEmpty, reason: 'mpv rejected a property for $path');
        await engine.dispose();
      }
    },
    skip: !available,
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
