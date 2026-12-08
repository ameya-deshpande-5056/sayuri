import 'package:flutter/material.dart';

import '../data/karaoke.dart';
import '../data/lrc.dart';

/// A lyric line whose words fill in as the song plays (G26).
///
/// Enhanced-LRC files stamp each word, so the highlight follows those times
/// instead of jumping at the line start: a long line lights up word by word.
/// Lines without word timings fall back to the plain line text, which keeps
/// ordinary `.lrc` files and plain lyrics rendering exactly as before.
class KaraokeLine extends StatelessWidget {
  const KaraokeLine({
    super.key,
    required this.line,
    required this.position,
    this.nextLineTime,
    this.textAlign = TextAlign.center,
    this.highlightColor,
    this.pendingColor,
    this.wordGap = const Duration(milliseconds: 600),
  });

  final LyricLine line;
  final Duration position;

  /// When the following line starts, used to finish the last word.
  final Duration? nextLineTime;
  final TextAlign textAlign;
  final Color? highlightColor;
  final Color? pendingColor;

  /// How long the final word takes to light up when nothing follows it.
  final Duration wordGap;

  @override
  Widget build(BuildContext context) {
    final main = _buildMain(context);
    if (!line.hasBackground) return main;
    // Background vocals (TTML `x-bg`) sit under the lead line in a smaller,
    // italic style, so a duet line reads as two voices (G32).
    final scheme = Theme.of(context).colorScheme;
    final base = DefaultTextStyle.of(context).style;
    return Column(
      crossAxisAlignment: textAlign == TextAlign.center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        main,
        Text(
          line.backgroundText!,
          textAlign: textAlign,
          style: base.copyWith(
            fontSize: (base.fontSize ?? 16) * 0.82,
            fontStyle: FontStyle.italic,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.65),
          ),
        ),
      ],
    );
  }

  Widget _buildMain(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    if (line.words.isEmpty) {
      return Text(line.text, style: base, textAlign: textAlign);
    }
    final scheme = Theme.of(context).colorScheme;
    final highlight = highlightColor ?? scheme.primary;
    final pending =
        pendingColor ?? scheme.onSurfaceVariant.withValues(alpha: 0.72);

    final spans = <InlineSpan>[];
    for (var index = 0; index < line.words.length; index++) {
      final word = line.words[index];
      final next = index + 1 < line.words.length
          ? line.words[index + 1].time
          : (nextLineTime ?? word.time + wordGap);
      final progress = wordProgress(word, next, position);
      spans.add(
        TextSpan(
          text: index == line.words.length - 1 ? word.text : '${word.text} ',
          style: TextStyle(
            color: Color.lerp(pending, highlight, progress),
            fontWeight: progress >= 1 ? FontWeight.w700 : base.fontWeight,
          ),
        ),
      );
    }

    return Text.rich(
      TextSpan(style: base, children: spans),
      textAlign: textAlign,
    );
  }
}
