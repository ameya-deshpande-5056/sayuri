import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/lyrics/data/ttml.dart';

const _ttml = '''<?xml version="1.0" encoding="UTF-8"?>
<tt xmlns="http://www.w3.org/ns/ttml" xmlns:ttm="http://www.w3.org/ns/ttml#metadata">
  <head>
    <metadata>
      <ttm:title>Test Song</ttm:title>
      <ttm:agent type="person" xml:id="v1">Singer</ttm:agent>
    </metadata>
  </head>
  <body>
    <div>
      <p begin="00:00:05.000" end="00:00:08.000">
        <span begin="00:00:05.000">Hel</span><span begin="00:00:05.500">lo</span>
      </p>
      <p begin="6.5s" end="10s">Plain line with &amp; entity</p>
      <p begin="00:00:11.000" end="00:00:15.000">
        <span begin="00:00:11.000">Main phrase</span>
        <span ttm:role="x-bg" begin="00:00:12.000">(oh oh)</span>
      </p>
    </div>
  </body>
</tt>''';

void main() {
  test('detects TTML documents', () {
    expect(TtmlParser.looksLikeTtml(_ttml), isTrue);
    expect(TtmlParser.looksLikeTtml('[00:01.00]plain lrc'), isFalse);
  });

  test('parses lines, word spans and background vocals', () {
    final lyrics = TtmlParser.parse(_ttml);
    expect(lyrics.metadata.title, 'Test Song');
    expect(lyrics.metadata.artist, 'Singer');
    expect(lyrics.lines, hasLength(3));

    final first = lyrics.lines.first;
    expect(first.time, const Duration(seconds: 5));
    expect(first.text, 'Hel lo');
    expect(first.words.map((w) => w.time), const [
      Duration(seconds: 5),
      Duration(milliseconds: 5500),
    ]);

    final plain = lyrics.lines[1];
    expect(plain.time, const Duration(milliseconds: 6500));
    expect(plain.text, 'Plain line with & entity');
    expect(plain.words, isEmpty);

    final last = lyrics.lines.last;
    expect(last.text, 'Main phrase');
    expect(last.backgroundText, '(oh oh)');
    expect(last.backgroundWords.single.time, const Duration(seconds: 12));
  });

  test('sorts lines by start time even when the file does not', () {
    const unsorted = '''
<tt><body>
  <p begin="10s">Second</p>
  <p begin="2s">First</p>
</body></tt>''';
    final lyrics = TtmlParser.parse(unsorted);
    expect(lyrics.lines.map((l) => l.text), ['First', 'Second']);
  });

  test('handles frame-based timestamps', () {
    const framed = '''
<tt><body><p begin="00:00:01:15">Frame</p></body></tt>''';
    final lyrics = TtmlParser.parse(framed);
    expect(lyrics.lines.single.time, const Duration(milliseconds: 1500));
  });
}
