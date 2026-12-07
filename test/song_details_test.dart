import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/models/models.dart';
import 'package:sayuri/core/widgets/common.dart';
import 'package:sayuri/features/library/data/song_specs.dart';
import 'package:sayuri/features/player/presentation/song_details_sheet.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

void main() {
  test('formatAudioTelemetry preserves >1000 kbps and normalizes tag formats',
      () {
    const flac = Song(
      id: 1,
      path: '/music/lossless.flac',
      title: 'Lossless',
      duration: Duration(minutes: 3),
      format: 'flac',
      bitrate: 1411,
      sampleRate: 44100,
    );
    expect(formatAudioTelemetry(flac), 'FLAC • 1411 kbps • 44.1 kHz');

    const mp3WithId3Format = Song(
      id: 2,
      path: '/music/track.mp3',
      title: 'Track',
      duration: Duration(minutes: 3),
      format: 'ID3v2.3',
      bitrate: 320,
      sampleRate: 48000,
    );
    expect(formatAudioTelemetry(mp3WithId3Format), 'MP3 • 320 kbps • 48 kHz');
  });

  testWidgets('SongDetailsSheet renders audio specs, file info, and metadata',
      (tester) async {
    const song = Song(
      id: 42,
      path: '/music/Artist/Album/01 Track.flac',
      title: 'Track Title',
      artist: 'Artist Name',
      album: 'Album Name',
      genre: 'Electronic',
      year: 2024,
      trackNumber: 1,
      duration: Duration(minutes: 4, seconds: 12),
      sizeBytes: 32 * 1024 * 1024,
      bitrate: 1050,
      sampleRate: 96000,
      channels: 2,
      format: 'flac',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          songAudioSpecsProvider(song.path).overrideWith(
            (ref) async => const AudioTags(
              extraTags: {
                'Description': 'Live studio session recording',
                'Composer': 'A. Composer',
              },
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SongDetailsSheet(song: song),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('FLAC'), findsOneWidget);
    expect(find.text('96 kHz'), findsOneWidget);
    expect(find.text('1050 kbps'), findsWidgets);
    expect(find.text('Stereo'), findsOneWidget);
    expect(find.text('Hi-Res Audio'), findsOneWidget);
    expect(find.byType(MarqueeText), findsNWidgets(2));
    expect(find.text('01 Track.flac'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Live studio session recording'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Electronic'), findsOneWidget);
    expect(find.text('Description'), findsOneWidget);
    expect(find.text('Live studio session recording'), findsOneWidget);
    expect(find.text('Composer'), findsOneWidget);
    expect(find.text('A. Composer'), findsOneWidget);

    // All visible spec tiles and detail rows must not clip.
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      final inMarquee = find
          .ancestor(
            of: find.byWidget(text),
            matching: find.byType(MarqueeText),
          )
          .evaluate()
          .isNotEmpty;
      if (inMarquee) continue;
      expect(text.overflow, isNot(TextOverflow.ellipsis));
      expect(text.maxLines, isNull);
    }
  });
}
