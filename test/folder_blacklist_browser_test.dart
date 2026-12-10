import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sayuri/core/database/sayuri_database.dart';
import 'package:sayuri/core/settings/settings_controller.dart';
import 'package:sayuri/features/library/data/library_providers.dart';
import 'package:sayuri/features/library/data/media_scanner.dart';
import 'package:sayuri/features/player/data/player_controller.dart';
import 'package:sayuri/features/settings/presentation/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('pickFolderDialog browses subdirectories, navigates up, and confirms selection',
      (tester) async {
    final root = Directory.systemTemp.createTempSync('sayuri_folder_picker_');
    addTearDown(() => root.deleteSync(recursive: true));
    final subA = Directory(p.join(root.path, 'Alpha'))..createSync();
    final subB = Directory(p.join(subA.path, 'Nested'))..createSync();
    Directory(p.join(root.path, 'Empty')).createSync();

    String? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  selected = await pickFolderDialog(
                    context,
                    title: 'Blacklist folder',
                    rootsLoader: () async => [root.path],
                  );
                },
                child: const Text('Open picker'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();

    // Should open the single root and show Alpha and Empty.
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('Empty'), findsOneWidget);

    // Navigate into Alpha -> Nested.
    await tester.tap(find.text('Alpha'));
    await tester.pumpAndSettle();
    expect(find.text('Nested'), findsOneWidget);

    await tester.tap(find.text('Nested'));
    await tester.pumpAndSettle();
    expect(find.text('No subfolders'), findsOneWidget);

    // Navigate back up to Alpha.
    await tester.tap(find.byTooltip('Up'));
    await tester.pumpAndSettle();
    expect(find.text('Nested'), findsOneWidget);

    // Confirm selection of Alpha.
    await tester.tap(find.text('Select this folder'));
    await tester.pumpAndSettle();
    expect(selected, p.normalize(subA.path));
    expect(subB.existsSync(), isTrue);
  });

  test('Folder blacklisting excludes folder & subdirs, persists, preserves files on disk, and re-indexes on removal without duplicates',
      () async {
    final root = Directory.systemTemp.createTempSync('sayuri_blacklist_flow_');
    addTearDown(() => root.deleteSync(recursive: true));

    final keepDir = Directory(p.join(root.path, 'Keep'))..createSync();
    final dropDir = Directory(p.join(root.path, 'Drop'))..createSync();
    final nestedDropDir = Directory(p.join(dropDir.path, 'Sub'))..createSync();

    final keepFile = File(p.join(keepDir.path, 'keep.flac'))
      ..writeAsBytesSync('fLaC\x00\x00\x00\x22'.codeUnits);
    final dropFile = File(p.join(dropDir.path, 'drop1.flac'))
      ..writeAsBytesSync('fLaC\x00\x00\x00\x22'.codeUnits);
    final nestedDropFile = File(p.join(nestedDropDir.path, 'drop2.flac'))
      ..writeAsBytesSync('fLaC\x00\x00\x00\x22'.codeUnits);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = SayuriDatabase.memory();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        scanControllerProvider.overrideWith(
          (ref) => ScanController(
            ref,
            scanRunner: ({
              required List<String> roots,
              required Set<String> excluded,
              required Set<String> excludedSongs,
              void Function(ScanProgress)? onProgress,
            }) {
              return MediaScanner(
                database: db,
                probeDurations: false,
                artworkDirectory: root,
              ).scan(
                [root.path],
                excluded: excluded,
                excludedSongs: excludedSongs,
                onProgress: onProgress,
              );
            },
          ),
        ),
      ],
    );
    addTearDown(() async {
      container.dispose();
      await db.close();
    });

    // Initial scan indexes all 3 audio files.
    await MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: root,
    ).scan([root.path]);
    expect((await db.songs()).length, 3);

    // Blacklist Drop folder.
    await container
        .read(libraryActionsProvider)
        .setFolderBlacklisted(dropDir.path, true);

    final afterBlacklist = await db.songs();
    expect(afterBlacklist.map((s) => s.path).toList(), [keepFile.path]);
    // Files on disk are NOT deleted.
    expect(dropFile.existsSync(), isTrue);
    expect(nestedDropFile.existsSync(), isTrue);

    // Persisted in folder_rules and excluded on subsequent scans.
    final blacklisted = await db.blacklistedFolders();
    expect(blacklisted, contains(p.normalize(dropDir.path)));
    await MediaScanner(
      database: db,
      probeDurations: false,
      artworkDirectory: root,
    ).scan([root.path], excluded: blacklisted);
    expect((await db.songs()).map((s) => s.path).toList(), [keepFile.path]);

    // Remove Drop from blacklist: triggers refresh and re-indexes without duplicates.
    await container
        .read(libraryActionsProvider)
        .setFolderBlacklisted(dropDir.path, false);
    // Allow unawaited scanAll() to complete.
    await Future<void>.delayed(const Duration(milliseconds: 150));

    final afterUnblacklist = await db.songs();
    expect(afterUnblacklist.length, 3);
    expect(
      afterUnblacklist.map((s) => s.path).toSet(),
      {keepFile.path, dropFile.path, nestedDropFile.path},
    );
  });
}
