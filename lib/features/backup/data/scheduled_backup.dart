import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../../../core/database/sayuri_database.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../home/data/recommendation_jobs.dart';
import '../../player/data/player_controller.dart';
import 'backup_schedule.dart';
import 'backup_service.dart';

/// Where the last automatic run is recorded, outside the settings JSON, so the
/// background isolate and the app agree on it.
const lastBackupKey = 'sayuri.backup.last';

/// The directory backups are written to.
const backupFolderName = 'sayuri-backups';

/// Runs a backup if the configured interval says one is due.
///
/// Returns the file written, or null when the interval is off or not yet due.
/// This is shared by the Android WorkManager task and the desktop timer.
Future<File?> runScheduledBackup() async {
  final preferences = await SharedPreferences.getInstance();
  final settings = SettingsController.readFrom(preferences);
  final schedule = BackupSchedule(settings.backupInterval);
  final stored = preferences.getInt(lastBackupKey);
  final last = stored == null
      ? settings.lastBackupAt
      : DateTime.fromMillisecondsSinceEpoch(stored);
  if (!schedule.isDue(DateTime.now(), last)) return null;

  final database = await SayuriDatabase.openDefault();
  try {
    final bundle = await BackupService(database: database).export(settings);
    final customDir = settings.backupFolder;
    final Directory directory;
    if (customDir != null && customDir.isNotEmpty) {
      directory = Directory(customDir);
    } else {
      final documents = await getApplicationDocumentsDirectory();
      directory = Directory('${documents.path}/$backupFolderName');
    }
    if (!directory.existsSync()) directory.createSync(recursive: true);
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final file = File('${directory.path}/sayuri-backup-$stamp.json');
    await file.writeAsString(jsonEncode(bundle.toJson()));
    await preferences.setInt(lastBackupKey, DateTime.now().millisecondsSinceEpoch);
    _prune(directory);
    return file;
  } finally {
    await database.close();
  }
}

/// Keeps the five newest automatic backups and deletes older ones.
void _prune(Directory directory) {
  final files = directory
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => b.path.compareTo(a.path));
  for (final file in files.skip(5)) {
    try {
      file.deleteSync();
    } catch (_) {
      // A locked file can be retried on the next run.
    }
  }
}

/// The WorkManager entry point. Must be top level and annotated for AOT.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      if (task == RecommendationScheduler.taskName) {
        await runRecommendationMaintenance();
      } else {
        await runScheduledBackup();
      }
      return true;
    } catch (_) {
      return false;
    }
  });
}

/// Registers (or clears) the periodic background backup for the current setting.
///
/// Android uses WorkManager, so the backup runs even when Sayuri is closed.
/// Desktop platforms run a lightweight in-process timer while Sayuri is open.
class BackupScheduler {
  BackupScheduler({required this.database, this.workmanager});

  final SayuriDatabase database;
  final Workmanager? workmanager;

  static const taskName = 'sayuri.backup';

  Timer? _timer;

  Future<void> reconcile(AppSettings settings) async {
    final schedule = BackupSchedule(settings.backupInterval);
    if (kIsWeb) return;
    // Widget tests must not leave timers running or touch WorkManager.
    if (Platform.environment['FLUTTER_TEST'] == 'true') return;
    if (defaultTargetPlatform == TargetPlatform.android) {
      await _configureAndroid(schedule);
    } else {
      _configureDesktop(schedule);
    }
  }

  Future<void> _configureAndroid(BackupSchedule schedule) async {
    final manager = workmanager ?? Workmanager();
    await manager.initialize(backupCallbackDispatcher);
    if (!schedule.enabled) {
      await manager.cancelByUniqueName(taskName);
      return;
    }
    // WorkManager's minimum periodic interval is 15 minutes; the worker itself
    // checks the real interval before writing a backup.
    await manager.registerPeriodicTask(
      taskName,
      taskName,
      frequency: const Duration(hours: 6),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      constraints: Constraints(networkType: NetworkType.notRequired),
    );
  }

  void _configureDesktop(BackupSchedule schedule) {
    _timer?.cancel();
    _timer = null;
    if (!schedule.enabled) return;
    // A worker cannot outlive the app on desktop; the timer checks the stored
    // interval, so a daily backup happens within 30 minutes of opening Sayuri.
    unawaited(runScheduledBackup());
    _timer = Timer.periodic(
      const Duration(minutes: 30),
      (_) => unawaited(runScheduledBackup()),
    );
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Keeps the OS-level backup schedule in sync with the settings.
final backupSchedulerProvider = Provider<BackupScheduler>((ref) {
  final scheduler = BackupScheduler(database: ref.read(databaseProvider));
  ref.listen<AppSettings>(settingsProvider, (previous, next) {
    unawaited(scheduler.reconcile(next));
  });
  unawaited(scheduler.reconcile(ref.read(settingsProvider)));
  ref.onDispose(scheduler.dispose);
  return scheduler;
});
