/// Decides when the next automatic backup is due.
///
/// This is pure so the schedule can be unit tested without a scheduler.
class BackupSchedule {
  const BackupSchedule(this.interval);

  /// The stored preference value: `off`, `daily`, `weekly` or `monthly`.
  final String interval;

  static const off = BackupSchedule('off');

  Duration? get period => switch (interval.toLowerCase().trim()) {
        'daily' => const Duration(days: 1),
        'weekly' => const Duration(days: 7),
        'monthly' => const Duration(days: 30),
        _ => null,
      };

  bool get enabled => period != null;

  /// Whether a backup should run at [now], given the [last] run.
  bool isDue(DateTime now, DateTime? last) {
    final period = this.period;
    if (period == null) return false;
    if (last == null) return true;
    return !now.isBefore(last.add(period));
  }

  /// The next scheduled run, or null when scheduling is off.
  DateTime? nextRun(DateTime? last) {
    final period = this.period;
    if (period == null) return null;
    return (last ?? DateTime.now()).add(period);
  }
}
