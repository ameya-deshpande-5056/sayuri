/// Preset durations offered by the radial sleep-timer dial.
const List<Duration> sleepTimerPresets = [
  Duration(minutes: 5),
  Duration(minutes: 10),
  Duration(minutes: 15),
  Duration(minutes: 30),
  Duration(minutes: 45),
  Duration(minutes: 60),
  Duration(minutes: 90),
  Duration(minutes: 120),
];

/// A running sleep timer.
///
/// The timer either pauses playback when it expires, or finishes the current
/// track first when [finishCurrentTrack] is set.
class SleepTimer {
  SleepTimer({
    required this.deadline,
    this.finishCurrentTrack = false,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DateTime deadline;
  final bool finishCurrentTrack;
  final DateTime Function() _clock;

  Duration get remaining {
    final left = deadline.difference(_clock());
    return left.isNegative ? Duration.zero : left;
  }

  bool get expired => !remaining.isNegative && remaining == Duration.zero;

  /// Fraction elapsed, used by the dial's progress ring.
  double progress(Duration total) {
    if (total <= Duration.zero) return 0;
    final left = remaining.inMilliseconds / total.inMilliseconds;
    return (1 - left).clamp(0.0, 1.0);
  }
}

/// Starts a timer for [duration] and records the total for the dial.
class SleepTimerHandle {
  SleepTimerHandle({required this.total, required this.finishCurrentTrack, DateTime? now})
      : _startedAt = now ?? DateTime.now();

  final Duration total;
  final bool finishCurrentTrack;
  final DateTime _startedAt;

  late final SleepTimer timer = SleepTimer(
    deadline: _startedAt.add(total),
    finishCurrentTrack: finishCurrentTrack,
  );

  Duration get remaining => timer.remaining;
}

/// Formats a countdown as `mm:ss` or `h:mm:ss`.
String formatCountdown(Duration remaining) {
  if (remaining <= Duration.zero) return '0:00';
  final seconds = remaining.inSeconds % 60;
  final minutes = remaining.inMinutes % 60;
  final hours = remaining.inHours;
  if (hours > 0) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
  return '$minutes:${seconds.toString().padLeft(2, '0')}';
}
