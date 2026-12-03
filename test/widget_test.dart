import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/widgets/common.dart';

Widget host(Widget child) => MaterialApp(
      theme: ThemeData(useMaterial3: true),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('SongTile shows the title and artist', (tester) async {
    const song = Song(
      id: 1,
      path: '/music/a.mp3',
      title: 'Evening light',
      duration: Duration(minutes: 3, seconds: 20),
      artist: 'Sayuri Ensemble',
      album: 'Quiet rooms',
    );

    await tester.pumpWidget(host(const SongTile(song: song)));

    expect(find.text('Evening light'), findsOneWidget);
    expect(find.text('Sayuri Ensemble · Quiet rooms'), findsOneWidget);
    expect(find.text('3:20'), findsOneWidget);
  });

  testWidgets('SongTile in selection mode shows a checkbox', (tester) async {
    const song = Song(
      id: 2,
      path: '/music/b.mp3',
      title: 'Second',
      duration: Duration(minutes: 1),
    );

    await tester.pumpWidget(
      host(const SongTile(song: song, selectionMode: true, selected: true)),
    );

    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
  });

  testWidgets('EmptyState renders its copy and action', (tester) async {
    await tester.pumpWidget(
      host(EmptyState(
        icon: Icons.music_off_rounded,
        title: 'No songs yet',
        message: 'Scan a folder to begin.',
        action: FilledButton(
          onPressed: () {},
          child: const Text('Scan'),
        ),
      )),
    );

    expect(find.text('No songs yet'), findsOneWidget);
    expect(find.text('Scan a folder to begin.'), findsOneWidget);
    expect(find.text('Scan'), findsOneWidget);
  });

  testWidgets('SegmentedPills reports the chosen value', (tester) async {
    var selected = 'Day';
    await tester.pumpWidget(
      host(
        SegmentedPills<String>(
          values: const ['Day', 'Week', 'Month'],
          selected: selected,
          labelBuilder: (value) => value,
          onSelected: (value) => selected = value,
        ),
      ),
    );

    await tester.tap(find.text('Week'));
    expect(selected, 'Week');
  });

  testWidgets('CountUpText animates to the final value', (tester) async {
    await tester.pumpWidget(
      host(const CountUpText(value: 42, suffix: ' plays')),
    );
    expect(find.textContaining('plays'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('42 plays'), findsOneWidget);
  });
}
