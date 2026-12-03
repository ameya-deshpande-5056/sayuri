import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/backup/data/backup_schedule.dart';

void main() {
  final now = DateTime(2026, 12, 3, 18);

  test('off never runs a backup', () {
    const schedule = BackupSchedule('off');
    expect(schedule.enabled, isFalse);
    expect(schedule.period, isNull);
    expect(schedule.isDue(now, null), isFalse);
    expect(schedule.isDue(now, now.subtract(const Duration(days: 30))), isFalse);
    expect(schedule.nextRun(now), isNull);
  });

  test('a first backup runs immediately', () {
    for (final interval in ['daily', 'weekly', 'monthly']) {
      expect(BackupSchedule(interval).isDue(now, null), isTrue,
          reason: interval);
    }
  });

  test('daily runs after a day, not before', () {
    const schedule = BackupSchedule('daily');
    expect(
      schedule.isDue(now, now.subtract(const Duration(hours: 23))),
      isFalse,
    );
    expect(
      schedule.isDue(now, now.subtract(const Duration(hours: 25))),
      isTrue,
    );
  });

  test('weekly and monthly use their windows', () {
    expect(
      const BackupSchedule('weekly')
          .isDue(now, now.subtract(const Duration(days: 8))),
      isTrue,
    );
    expect(
      const BackupSchedule('weekly')
          .isDue(now, now.subtract(const Duration(days: 3))),
      isFalse,
    );
    expect(
      const BackupSchedule('monthly')
          .isDue(now, now.subtract(const Duration(days: 31))),
      isTrue,
    );
  });

  test('nextRun reports the following window', () {
    expect(
      const BackupSchedule('daily').nextRun(now),
      now.add(const Duration(days: 1)),
    );
  });

  test('unknown or different-case intervals are handled', () {
    expect(const BackupSchedule('DAILY').period, const Duration(days: 1));
    expect(const BackupSchedule('sometimes').enabled, isFalse);
  });
}
