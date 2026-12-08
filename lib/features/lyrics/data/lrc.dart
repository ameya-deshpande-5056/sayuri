/// A single timed word inside an enhanced-LRC line.
class LyricWord {
  const LyricWord({required this.time, required this.text});

  final Duration time;
  final String text;

  bool isBefore(Duration position) => time <= position;

  @override
  bool operator ==(Object other) =>
      other is LyricWord && other.time == time && other.text == text;

  @override
  int get hashCode => Object.hash(time, text);

  @override
  String toString() => 'LyricWord(${time.inMilliseconds}ms, "$text")';
}

/// A single timed lyric line.
class LyricLine {
  const LyricLine({
    required this.time,
    required this.text,
    this.words = const [],
    this.backgroundText,
    this.backgroundWords = const [],
  });

  final Duration time;
  final String text;

  /// Word timings from `<mm:ss.xx>` tags, empty for plain synced lines.
  final List<LyricWord> words;

  /// Background vocal phrase from a TTML `ttm:role="x-bg"` span (G32).
  final String? backgroundText;

  /// Word timings inside that background span, when the file times them.
  final List<LyricWord> backgroundWords;

  bool get hasWords => words.isNotEmpty;

  bool get hasBackground =>
      backgroundText != null && backgroundText!.trim().isNotEmpty;

  bool isBefore(Duration position) => time <= position;

  @override
  bool operator ==(Object other) =>
      other is LyricLine &&
      other.time == time &&
      other.text == text &&
      other.backgroundText == backgroundText &&
      _sameWords(other.words, words);

  @override
  int get hashCode =>
      Object.hash(time, text, Object.hashAll(words), backgroundText);

  @override
  String toString() => 'LyricLine(${time.inMilliseconds}ms, "$text", '
      '${words.length} words)';
}

bool _sameWords(List<LyricWord> a, List<LyricWord> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Metadata carried inside an LRC file.
class LyricsMetadata {
  const LyricsMetadata({this.title, this.artist, this.album, this.author, this.offset = Duration.zero});

  final String? title;
  final String? artist;
  final String? album;
  final String? author;

  /// Global timing offset applied to every line.
  final Duration offset;

  bool get isEmpty =>
      title == null && artist == null && album == null && author == null;
}

/// Parsed lyrics: either time-synced, plain, or both.
class Lyrics {
  const Lyrics({
    this.lines = const [],
    this.plain = '',
    this.metadata = const LyricsMetadata(),
  });

  final List<LyricLine> lines;
  final String plain;
  final LyricsMetadata metadata;

  bool get isEmpty => lines.isEmpty && plain.trim().isEmpty;
  bool get isSynced => lines.isNotEmpty;

  /// Index of the active line for [position], or −1 when none has started.
  int activeIndex(Duration position) {
    var index = -1;
    for (var i = 0; i < lines.length; i++) {
      if (lines[i].time <= position) {
        index = i;
      } else {
        break;
      }
    }
    return index;
  }

  /// Source text, used by the editor.
  String toLrc() {
    final buffer = StringBuffer();
    final meta = metadata;
    if (meta.artist != null) buffer.writeln('[ar:${meta.artist}]');
    if (meta.album != null) buffer.writeln('[al:${meta.album}]');
    if (meta.title != null) buffer.writeln('[ti:${meta.title}]');
    if (meta.author != null) buffer.writeln('[by:${meta.author}]');
    if (meta.offset != Duration.zero) {
      buffer.writeln('[offset:${meta.offset.inMilliseconds}]');
    }
    for (final line in lines) {
      if (line.words.isEmpty) {
        buffer.writeln('${_stamp(line.time)}${line.text}');
        continue;
      }
      // Enhanced LRC: a word tag before every word keeps the timings when the
      // editor saves the file back.
      final words = StringBuffer(_stamp(line.time));
      for (final word in line.words) {
        words
          ..write('<${_wordStamp(word.time)}>')
          ..write(word.text)
          ..write(' ');
      }
      buffer.writeln(words.toString().trimRight());
    }
    if (lines.isEmpty && plain.isNotEmpty) buffer.write(plain);
    return buffer.toString().trimRight();
  }
}

String _stamp(Duration time) => '[${_wordStamp(time)}]';

String _wordStamp(Duration time) {
  final minutes = time.inMinutes;
  final seconds = time.inSeconds % 60;
  final hundredths = (time.inMilliseconds % 1000) ~/ 10;
  return '${minutes.toString().padLeft(2, '0')}:'
      '${seconds.toString().padLeft(2, '0')}.'
      '${hundredths.toString().padLeft(2, '0')}';
}

/// Robust LRC parser.
///
/// Supports several timestamps per line (repeated lines are duplicated),
/// `[mm:ss.xx]` and `[mm:ss.xxx]` stamps, `[hh:mm:ss.xx]`, metadata tags and
/// plain text fallback when no stamps exist.
class LrcParser {
  const LrcParser._();

  static final RegExp _timeTag = RegExp(
    r'\[(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?\]',
  );

  static final RegExp _metaTag = RegExp(r'^\[(\w+):(.*)\]$');

  static final RegExp _wordTag = RegExp(
    r'<(\d{1,3}):(\d{1,2})(?:[.:](\d{1,3}))?>',
  );

  static Lyrics parse(String raw) {
    final lines = <LyricLine>[];
    final plainLines = <String>[];
    String? title, artist, album, author;
    var offset = Duration.zero;
    var sawTimestamp = false;

    for (final rawLine in raw.split(RegExp(r'\r\n|\r|\n'))) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final meta = _metaTag.firstMatch(line);
      if (meta != null && !_timeTag.hasMatch(line)) {
        final key = meta.group(1)!.toLowerCase();
        final value = meta.group(2)!.trim();
        switch (key) {
          case 'ti':
            title = value.isEmpty ? null : value;
          case 'ar':
            artist = value.isEmpty ? null : value;
          case 'al':
            album = value.isEmpty ? null : value;
          case 'by':
            author = value.isEmpty ? null : value;
          case 'offset':
            final ms = int.tryParse(value);
            if (ms != null) offset = Duration(milliseconds: ms);
          default:
            break;
        }
        continue;
      }

      final matches = _timeTag.allMatches(line).toList();
      if (matches.isEmpty) {
        plainLines.add(line);
        continue;
      }
      sawTimestamp = true;
      for (final match in matches) {
        final time = _durationFrom(match);
        final split = _splitWords(
          line.replaceAll(_timeTag, ''),
          time,
        );
        lines.add(LyricLine(
          time: time,
          text: split.text,
          words: split.words,
        ));
      }
    }

    lines.sort((a, b) => a.time.compareTo(b.time));
    if (offset != Duration.zero) {
      final shifted = <LyricLine>[];
      for (final line in lines) {
        shifted.add(LyricLine(
          time: _shift(line.time, offset),
          text: line.text,
          words: [
            for (final word in line.words)
              LyricWord(time: _shift(word.time, offset), text: word.text),
          ],
          backgroundText: line.backgroundText,
          backgroundWords: [
            for (final word in line.backgroundWords)
              LyricWord(time: _shift(word.time, offset), text: word.text),
          ],
        ));
      }
      lines
        ..clear()
        ..addAll(shifted);
    }

    return Lyrics(
      lines: sawTimestamp ? lines : const [],
      plain: plainLines.join('\n'),
      metadata: LyricsMetadata(
        title: title,
        artist: artist,
        album: album,
        author: author,
        offset: offset,
      ),
    );
  }

  /// Whether the text looks like it has any timestamps.
  static bool looksSynced(String raw) => _timeTag.hasMatch(raw);

  /// Whether the text carries enhanced-LRC word timings.
  static bool looksWordSynced(String raw) => _wordTag.hasMatch(raw);

  static Duration _durationFrom(RegExpMatch match) {
    final minutes = int.tryParse(match.group(1)!) ?? 0;
    final seconds = int.tryParse(match.group(2)!) ?? 0;
    final fractionRaw = match.group(3) ?? '';
    final fraction = fractionRaw.isEmpty
        ? 0
        : (int.parse(fractionRaw.padRight(3, '0')) / 1000 * 1000).round();
    return Duration(
      minutes: minutes,
      seconds: seconds,
      milliseconds: fraction,
    );
  }

  static Duration _shift(Duration value, Duration offset) {
    final shifted = value - offset;
    return shifted < Duration.zero ? Duration.zero : shifted;
  }

  /// Splits `<mm:ss.xx>`-tagged text into words.
  ///
  /// Text before the first tag belongs to the line's own timestamp, so a line
  /// that only starts tagging midway still renders every word.
  static ({String text, List<LyricWord> words}) _splitWords(
    String raw,
    Duration lineTime,
  ) {
    final matches = _wordTag.allMatches(raw).toList();
    if (matches.isEmpty) return (text: raw.trim(), words: const []);
    final words = <LyricWord>[];
    var cursor = 0;
    var time = lineTime;
    for (final match in matches) {
      final chunk = raw.substring(cursor, match.start).trim();
      if (chunk.isNotEmpty) words.add(LyricWord(time: time, text: chunk));
      time = _durationFrom(match);
      cursor = match.end;
    }
    final tail = raw.substring(cursor).trim();
    if (tail.isNotEmpty) words.add(LyricWord(time: time, text: tail));
    return (text: words.map((word) => word.text).join(' '), words: words);
  }
}

/// A single unsynced paragraph, split on blank lines for plain rendering.
List<String> plainParagraphs(String plain) => plain
    .split(RegExp(r'\n\s*\n'))
    .map((p) => p.trim())
    .where((p) => p.isNotEmpty)
    .toList();
