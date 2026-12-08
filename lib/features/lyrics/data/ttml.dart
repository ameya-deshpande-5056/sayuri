import 'lrc.dart';

/// Parser for TTML timed lyrics (Apple Music / distribution style), including
/// background-vocal spans (G32).
///
/// A TTML lyric file is XML, but only a small, well-defined subset matters for
/// playback: `<p begin end>` lines, `<span begin>` word timings and
/// `<span ttm:role="x-bg">` background vocals. Parsing that subset directly
/// keeps the dependency list unchanged (no XML package) and is tolerant of the
/// namespace prefixes and attributes different distributors emit.
class TtmlParser {
  const TtmlParser._();

  static final RegExp _paragraph = RegExp(
    r'<p\b([^>]*)>(.*?)</p>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _span = RegExp(
    r'<span\b([^>]*)>(.*?)</span>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _tag = RegExp(r'<[^>]+>');

  /// True when the text looks like a TTML document.
  static bool looksLikeTtml(String raw) {
    final lower = raw.toLowerCase();
    return lower.contains('<tt') &&
        (lower.contains('<p ') || lower.contains('<p>')) &&
        lower.contains('</tt>');
  }

  static Lyrics parse(String raw) {
    final lines = <LyricLine>[];
    String? title;
    String? artist;

    final titleMatch =
        RegExp(r'<ttm:title>(.*?)</ttm:title>', dotAll: true).firstMatch(raw);
    if (titleMatch != null) {
      title = _cleanText(titleMatch.group(1)!);
    }
    final artistMatch =
        RegExp(r'<ttm:agent[^>]*type="person"[^>]*>(.*?)</ttm:agent>',
                dotAll: true)
            .firstMatch(raw);
    if (artistMatch != null) {
      artist = _cleanText(artistMatch.group(1)!);
    }

    for (final match in _paragraph.allMatches(raw)) {
      final attrs = _attributes(match.group(1) ?? '');
      final begin = _parseTime(attrs['begin']);
      if (begin == null) continue;
      final body = match.group(2) ?? '';

      final mainWords = <LyricWord>[];
      final backgroundWords = <LyricWord>[];
      final mainParts = <String>[];
      final backgroundParts = <String>[];

      final spans = _span.allMatches(body).toList();
      if (spans.isEmpty) {
        final text = _cleanText(body);
        if (text.isNotEmpty) mainParts.add(text);
      } else {
        for (final span in spans) {
          final spanAttrs = _attributes(span.group(1) ?? '');
          final spanBody = span.group(2) ?? '';
          final isBackground =
              (spanAttrs['ttm:role'] ?? spanAttrs['role'] ?? '')
                  .toLowerCase()
                  .contains('bg');
          final text = _cleanText(spanBody);
          if (text.isEmpty) continue;
          if (isBackground) {
            // A background span can hold its own word spans (duet timing) or
            // just a phrase. Nested spans are flattened to their text here.
            backgroundParts.add(text);
            final ownBegin = _parseTime(spanAttrs['begin']);
            if (ownBegin != null) {
              backgroundWords.add(LyricWord(time: ownBegin, text: text));
            }
            continue;
          }
          final spanBegin = _parseTime(spanAttrs['begin']) ?? begin;
          mainParts.add(text);
          mainWords.add(LyricWord(time: spanBegin, text: text));
        }
      }

      final text = mainParts.join(' ').trim();
      final background = backgroundParts.join(' ').trim();
      if (text.isEmpty && background.isEmpty) continue;
      lines.add(LyricLine(
        time: begin,
        text: text,
        words: mainWords.length > 1 ? mainWords : const [],
        backgroundText: background.isEmpty ? null : background,
        backgroundWords: backgroundWords,
      ));
    }

    lines.sort((a, b) => a.time.compareTo(b.time));
    return Lyrics(
      lines: lines,
      metadata: LyricsMetadata(title: title, artist: artist),
    );
  }

  /// Parses a TTML clock: `hh:mm:ss.mmm`, `mm:ss.mmm`, `12.5s`, `450ms`, or
  /// `hh:mm:ss:ff` (frames at 30 fps, the common TTML default).
  static Duration? _parseTime(String? raw) {
    if (raw == null) return null;
    var text = raw.trim();
    if (text.isEmpty) return null;
    text = text.replaceAll('"', '').replaceAll("'", '');
    if (text.endsWith('ms')) {
      final ms = double.tryParse(text.substring(0, text.length - 2));
      return ms == null ? null : Duration(milliseconds: ms.round());
    }
    if (text.endsWith('s')) {
      final s = double.tryParse(text.substring(0, text.length - 1));
      return s == null ? null : Duration(milliseconds: (s * 1000).round());
    }
    final parts = text.split(':');
    double seconds;
    try {
      switch (parts.length) {
        case 3:
          seconds = int.parse(parts[0]) * 3600 +
              int.parse(parts[1]) * 60 +
              double.parse(parts[2]);
        case 4:
          // hh:mm:ss:frames
          final fps = 30.0;
          seconds = int.parse(parts[0]) * 3600 +
              int.parse(parts[1]) * 60 +
              int.parse(parts[2]) +
              int.parse(parts[3]) / fps;
        case 2:
          seconds = int.parse(parts[0]) * 60 + double.parse(parts[1]);
        default:
          seconds = double.parse(parts[0]);
      }
    } on FormatException {
      return null;
    }
    return Duration(milliseconds: (seconds * 1000).round());
  }

  static Map<String, String> _attributes(String raw) {
    final attrs = <String, String>{};
    for (final match in RegExp(r'([\w:-]+)\s*=\s*"([^"]*)"').allMatches(raw)) {
      attrs[match.group(1)!.toLowerCase()] = match.group(2)!;
    }
    return attrs;
  }

  static String _cleanText(String raw) => raw
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), ' ')
      .replaceAll(_tag, ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
