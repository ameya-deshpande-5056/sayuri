import 'lrc.dart';

/// Progress of the karaoke highlight inside [word], from 0 to 1.
///
/// [next] is when the following word starts (or the next line, for the final
/// word of a line); the highlight reaches full strength there. A word stamped
/// at the same instant as the next one counts as complete so it still lights
/// up instead of staying dark for its whole (zero-length) slot.
double wordProgress(LyricWord word, Duration next, Duration position) {
  if (position <= word.time) return 0;
  final span = next.inMicroseconds - word.time.inMicroseconds;
  if (span <= 0) return 1;
  final elapsed = position.inMicroseconds - word.time.inMicroseconds;
  return (elapsed / span).clamp(0.0, 1.0);
}
