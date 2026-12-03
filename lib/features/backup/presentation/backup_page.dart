import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../data/backup_schedule.dart';
import '../data/backup_service.dart';
import '../data/scheduled_backup.dart';

final backupServiceProvider = Provider<BackupService>((ref) {
  final service = BackupService(database: ref.watch(databaseProvider));
  ref.onDispose(() {});
  return service;
});

final backupFilesProvider = FutureProvider<List<BackupFile>>(
  (ref) => ref.watch(backupServiceProvider).list(),
);

/// Backup and restore with versioned JSON files.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  bool _busy = false;

  String _scheduleLine(AppSettings settings) {
    final schedule = BackupSchedule(settings.backupInterval);
    final next = schedule.nextRun(settings.lastBackupAt);
    final window = next == null
        ? 'automatic backups off'
        : 'next ${DateFormat.yMMMd().add_Hm().format(next)}';
    return 'Format v$backupVersion · interval ${settings.backupInterval} · '
        '$window';
  }

  Future<void> _createBackup() async {
    setState(() => _busy = true);
    try {
      final settings = ref.read(settingsProvider);
      final file = await ref.read(backupServiceProvider).write(settings);
      ref.read(settingsProvider.notifier).update(
            (current) => current.copyWith(lastBackupAt: DateTime.now()),
          );
      await ref
          .read(sharedPreferencesProvider)
          .setInt(lastBackupKey, DateTime.now().millisecondsSinceEpoch);
      ref.invalidate(backupFilesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Backup written: ${file.name} (${formatBytes(file.sizeBytes)})',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Backup failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restore(BackupFile file) async {
    final confirmed = await confirm(
      context,
      title: 'Restore ${file.name}?',
      message:
          'Playlists, pins, favourites and play history are merged back into '
          'your library. Songs already on disk are matched by path.',
      action: 'Restore',
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy = true);
    try {
      final bundle = await ref.read(backupServiceProvider).read(file.path);
      final report = await ref.read(backupServiceProvider).restore(bundle);
      ref.read(libraryRevisionProvider.notifier).state++;
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(report.describe())));
    } on BackupFormatException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Restore failed: $error')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final files = ref.watch(backupFilesProvider);
    final settings = ref.watch(settingsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Backup & restore')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Versioned JSON backup',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Each backup stores playlists, pinned items, play history, '
                      'favourites, folder rules and every preference. Files are '
                      'written to Sayuri’s private storage; nothing is uploaded.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _scheduleLine(settings),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _createBackup,
                            icon: _busy
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.backup_rounded),
                            label: const Text('Back up now'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SectionHeader(title: 'Saved backups'),
          files.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (error, _) => EmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Could not read backups',
              message: '$error',
            ),
            data: (list) => list.isEmpty
                ? const EmptyState(
                    compact: true,
                    icon: Icons.inventory_2_outlined,
                    title: 'No backups yet',
                    message: 'Create your first backup and it appears here.',
                  )
                : Column(
                    children: [
                      for (final file in list)
                        ListTile(
                          leading: const Icon(Icons.description_outlined),
                          title: Text(file.name, maxLines: 1),
                          subtitle: Text(
                            '${formatRelativeDate(file.createdAt)} · '
                            '${formatBytes(file.sizeBytes)}',
                          ),
                          trailing: IconButton(
                            tooltip: 'Restore this backup',
                            onPressed: _busy ? null : () => _restore(file),
                            icon: const Icon(Icons.restore_rounded),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
