import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/lyrics/data/lrc.dart';

void main() {
  group('LrcParser', () {
    test('parses synced lines in order', () {
      final lyrics = LrcParser.parse('''
[00:12.40]First line
[00:18.10]Second line
[01:02.50]Third line
''');
      expect(lyrics.isSynced, isTrue);
      expect(lyrics.lines, hasLength(3));
      expect(lyrics.lines.first.time, const Duration(seconds: 12, milliseconds: 400));
      expect(lyrics.lines[1].text, 'Second line');
      expect(lyrics.lines.last.time, const Duration(minutes: 1, seconds: 2, milliseconds: 500));
    });

    test('supports several timestamps on one line', () {
      final lyrics = LrcParser.parse('[00:10.00][00:20.00]Chorus');
      expect(lyrics.lines, hasLength(2));
      expect(lyrics.lines.map((line) => line.text), ['Chorus', 'Chorus']);
    });

    test('reads metadata tags', () {
      final lyrics = LrcParser.parse('''
[ti:Example]
[ar:Someone]
[al:Somewhere]
[by:Sayuri]
[00:01.00]Hello
''');
      expect(lyrics.metadata.title, 'Example');
      expect(lyrics.metadata.artist, 'Someone');
      expect(lyrics.metadata.album, 'Somewhere');
      expect(lyrics.lines.single.text, 'Hello');
    });

    test('falls back to plain lyrics without timestamps', () {
      final lyrics = LrcParser.parse('Line one\nLine two\n\nLine three');
      expect(lyrics.isSynced, isFalse);
      expect(lyrics.lines, isEmpty);
      expect(lyrics.plain.split('\n').first, 'Line one');
    });

    test('applies the global offset', () {
      final lyrics = LrcParser.parse('''
[offset:500]
[00:01.00]One
[00:02.00]Two
''');
      expect(lyrics.lines.first.time, const Duration(milliseconds: 500));
      expect(lyrics.lines.last.time, const Duration(milliseconds: 1500));
    });

    test('clamps negative times to zero', () {
      final lyrics = LrcParser.parse('''
[offset:2000]
[00:01.00]One
''');
      expect(lyrics.lines.single.time, Duration.zero);
    });

    test('activeIndex follows the playback position', () {
      final lyrics = LrcParser.parse('''
[00:05.00]A
[00:10.00]B
[00:20.00]C
''');
      expect(lyrics.activeIndex(const Duration(seconds: 1)), -1);
      expect(lyrics.activeIndex(const Duration(seconds: 6)), 0);
      expect(lyrics.activeIndex(const Duration(seconds: 10)), 1);
      expect(lyrics.activeIndex(const Duration(seconds: 30)), 2);
    });

    test('serialises back to a parseable LRC', () {
      final lyrics = LrcParser.parse('[00:01.50]Hello\n[00:12.25]World');
      final encoded = lyrics.toLrc();
      final reparsed = LrcParser.parse(encoded);
      expect(reparsed.lines, lyrics.lines);
    });

    test('splits plain lyrics into paragraphs', () {
      expect(plainParagraphs('one\n\ntwo\n\n\nthree'), ['one', 'two', 'three']);
    });
  });
}
