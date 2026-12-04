import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/lyrics/data/karaoke.dart';
import 'package:sayuri/features/lyrics/data/lrc.dart';
import 'package:sayuri/features/lyrics/presentation/karaoke_line.dart';

const _highlight = Color(0xFFE91E63);
const _pending = Color(0xFF9E9E9E);

List<TextSpan> _wordSpans(WidgetTester tester) {
  final text = tester.widget<Text>(find.byType(Text));
  final root = text.textSpan! as TextSpan;
  return root.children!.cast<TextSpan>();
}

void main() {
  group('enhanced LRC parsing (G26)', () {
    test('reads word tags into timed words and strips them from the text', () {
      final lyrics = LrcParser.parse(
        '[00:10.00]<00:10.00>Hello <00:10.50>big <00:11.00>world\n'
        '[00:12.00]Next line',
      );

      final line = lyrics.lines.first;
      expect(line.time, const Duration(seconds: 10));
      expect(line.text, 'Hello big world');
      expect(line.text, isNot(contains('<')));
      expect(line.hasWords, isTrue);
      expect(line.words.map((word) => word.text), ['Hello', 'big', 'world']);
      expect(line.words.map((word) => word.time), const [
        Duration(seconds: 10),
        Duration(seconds: 10, milliseconds: 500),
        Duration(seconds: 11),
      ]);

      // A line without word tags stays a plain synced line.
      expect(lyrics.lines[1].text, 'Next line');
      expect(lyrics.lines[1].hasWords, isFalse);
    });

    test('text before the first word tag takes the line timestamp', () {
      final line = LrcParser.parse('[00:10.00]Hello <00:10.50>world').lines.single;
      expect(line.text, 'Hello world');
      expect(line.words.map((word) => word.text), ['Hello', 'world']);
      expect(line.words.first.time, const Duration(seconds: 10));
      expect(line.words.last.time,
          const Duration(seconds: 10, milliseconds: 500));
    });

    test('word timings follow the global offset', () {
      final line = LrcParser.parse(
        '[offset:500]\n[00:10.00]<00:10.00>Hello <00:10.50>world',
      ).lines.single;
      expect(line.time, const Duration(milliseconds: 9500));
      expect(line.words.first.time, const Duration(milliseconds: 9500));
      expect(line.words.last.time, const Duration(milliseconds: 10000));
    });

    test('writes word tags back so an editor save keeps the timings', () {
      final source = '[00:10.00]<00:10.00>Hello <00:10.50>world\n'
          '[00:12.00]Plain line';
      final parsed = LrcParser.parse(source);
      final reparsed = LrcParser.parse(parsed.toLrc());

      expect(reparsed.lines, parsed.lines);
      expect(reparsed.lines.first.words, parsed.lines.first.words);
      expect(reparsed.toLrc(), parsed.toLrc());
      expect(parsed.toLrc(), contains('<00:10.50>world'));
    });

    test('ordinary files and plain lyrics are unaffected', () {
      final plain = LrcParser.parse('Just a line without singing');
      expect(plain.lines, isEmpty);
      expect(plain.plain, 'Just a line without singing');

      final synced = LrcParser.parse('[00:01.00]One\n[00:02.00]Two');
      expect(synced.lines.every((line) => line.words.isEmpty), isTrue);
      expect(synced.toLrc(), '[00:01.00]One\n[00:02.00]Two');
      expect(LrcParser.looksWordSynced('[00:01.00]<00:01.00>Hi'), isTrue);
      expect(LrcParser.looksWordSynced('[00:01.00]Hi'), isFalse);
    });
  });

  group('word progress', () {
    const word = LyricWord(time: Duration(seconds: 1), text: 'Hello');
    const next = Duration(seconds: 2);

    test('is zero until the word starts and one after the next word', () {
      expect(wordProgress(word, next, const Duration(seconds: 0)), 0);
      expect(wordProgress(word, next, const Duration(seconds: 1)), 0);
      expect(wordProgress(word, next, const Duration(seconds: 3)), 1);
    });

    test('interpolates between the two words', () {
      expect(
        wordProgress(word, next, const Duration(milliseconds: 1500)),
        closeTo(0.5, 1e-9),
      );
    });

    test('treats a zero-length slot as complete', () {
      expect(
        wordProgress(word, word.time, const Duration(milliseconds: 1100)),
        1,
      );
    });
  });

  group('KaraokeLine', () {
    const line = LyricLine(
      time: Duration(seconds: 1),
      text: 'Hello big world',
      words: [
        LyricWord(time: Duration(seconds: 1), text: 'Hello'),
        LyricWord(time: Duration(seconds: 1, milliseconds: 500), text: 'big'),
        LyricWord(time: Duration(seconds: 2), text: 'world'),
      ],
    );

    Future<void> pump(WidgetTester tester, Duration position) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DefaultTextStyle(
              style: const TextStyle(fontSize: 20),
              child: KaraokeLine(
                line: line,
                position: position,
                nextLineTime: const Duration(seconds: 3),
                highlightColor: _highlight,
                pendingColor: _pending,
              ),
            ),
          ),
        ),
      );
    }

    testWidgets('fills words in as the position advances', (tester) async {
      await pump(tester, const Duration(milliseconds: 1250));
      var spans = _wordSpans(tester);
      expect(spans.map((span) => span.text), ['Hello ', 'big ', 'world']);
      // Halfway through the first word's slot.
      expect(spans[0].style!.color, Color.lerp(_pending, _highlight, 0.5));
      expect(spans[1].style!.color, _pending);
      expect(spans[2].style!.color, _pending);

      await pump(tester, const Duration(milliseconds: 2500));
      spans = _wordSpans(tester);
      expect(spans[0].style!.color, _highlight);
      expect(spans[0].style!.fontWeight, FontWeight.w700);
      expect(spans[1].style!.color, _highlight);
      // The last word fades towards the next line's timestamp.
      expect(spans[2].style!.color, Color.lerp(_pending, _highlight, 0.5));

      await pump(tester, const Duration(seconds: 3));
      spans = _wordSpans(tester);
      expect(spans.every((span) => span.style!.color == _highlight), isTrue);
    });

    testWidgets('falls back to a plain line without word timings',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: DefaultTextStyle(
              style: TextStyle(fontSize: 20),
              child: KaraokeLine(
                line: LyricLine(
                  time: Duration(seconds: 1),
                  text: 'No word timings here',
                ),
                position: Duration(seconds: 2),
                highlightColor: _highlight,
                pendingColor: _pending,
              ),
            ),
          ),
        ),
      );
      expect(find.text('No word timings here'), findsOneWidget);
    });
  });
}
