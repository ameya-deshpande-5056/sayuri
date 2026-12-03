import 'dart:math' as math;

/// Crossfade curves and timing.
class Crossfade {
  const Crossfade._();

  /// Volume for the outgoing track given the position in the fade window.
  ///
  /// [elapsed] is the time spent inside the fade; [fadeDuration] is the total
  /// window. Uses an equal-power curve so the perceived loudness stays steady.
  static double fadeOut(Duration elapsed, Duration fadeDuration) {
    if (fadeDuration <= Duration.zero) return 1;
    final t = (elapsed.inMilliseconds / fadeDuration.inMilliseconds).clamp(0.0, 1.0);
    // Amplitude, not power: together with [fadeIn] this keeps cos² + sin² = 1,
    // so the total loudness stays steady through the overlap.
    return math.cos(t * math.pi / 2);
  }

  /// Volume for the incoming track mirroring [fadeOut].
  static double fadeIn(Duration elapsed, Duration fadeDuration) {
    if (fadeDuration <= Duration.zero) return 1;
    final t = (elapsed.inMilliseconds / fadeDuration.inMilliseconds).clamp(0.0, 1.0);
    return math.sin(t * math.pi / 2);
  }

  /// Whether the next track should already be prepared at [position].
  static bool shouldPrepareNext({
    required Duration position,
    required Duration duration,
    required Duration fadeDuration,
    required bool gapless,
  }) {
    if (duration <= Duration.zero) return false;
    final window = gapless ? math.max(fadeDuration.inMilliseconds, 5000) : fadeDuration.inMilliseconds;
    return duration.inMilliseconds - position.inMilliseconds <= window;
  }
}
