import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../backup/data/backup_service.dart';
import '../../backup/data/scheduled_backup.dart';
import '../../backup/presentation/backup_page.dart';
import '../../library/data/library_providers.dart';
import 'settings_page.dart' show pickFolderDialog;

/// Oto Music's "Backup & restore" sub-settings screen.
class BackupSettingsBody extends ConsumerStatefulWidget {
  const BackupSettingsBody({super.key});

  @override
  ConsumerState<BackupSettingsBody> createState() => _BackupSettingsBodyState();
}

class _BackupSettingsBodyState extends ConsumerState<BackupSettingsBody> {
  bool _busy = false;
  String _lastActiveInterval = 'daily';

  Future<void> _createBackup() async {
    setState(() => _busy = true);
    try {
      final settings = ref.read(settingsProvider);
      final bundle = await ref.read(backupServiceProvider).export(settings);
      final encoded = jsonEncode(bundle.toJson());
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .split('.')
          .first;
      final savedPath = await FilePicker.saveFile(
        dialogTitle: 'Create backup',
        fileName: 'sayuri-backup-$stamp.json',
        initialDirectory: settings.backupFolder,
        bytes: utf8.encode(encoded),
        mimeType: 'application/json',
      );
      if (savedPath == null) return;
      ref.read(settingsProvider.notifier).update(
            (s) => s.copyWith(lastBackupAt: DateTime.now()),
          );
      await ref
          .read(sharedPreferencesProvider)
          .setInt(lastBackupKey, DateTime.now().millisecondsSinceEpoch);
      ref.invalidate(backupFilesProvider);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Backup saved')),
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

  Future<void> _restoreFromBackup() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: 'Restore from backup',
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    final path = result.isEmpty ? null : result.first.path;
    if (path == null || !mounted) return;

    final confirmed = await confirm(
      context,
      title: 'Restore from backup?',
      message:
          'Playlists, pins, favourites and play history are merged back into '
          'your library. Songs already on disk are matched by path.',
      action: 'Restore',
    );
    if (!confirmed || !mounted) return;

    setState(() => _busy = true);
    try {
      final service = ref.read(backupServiceProvider);
      final bundle = await service.read(path);
      final report = await service.restore(bundle);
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Restore failed: $error')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    if (settings.backupInterval != 'off') {
      _lastActiveInterval = settings.backupInterval;
    }
    final autoEnabled = settings.backupInterval != 'off';
    final frequencyLabel = switch (
        autoEnabled ? settings.backupInterval : _lastActiveInterval) {
      'weekly' => 'Weekly',
      'monthly' => 'Monthly',
      _ => 'Daily',
    };

    Widget groupHeader(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            title,
            style: text.labelMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        );

    Widget groupCard(List<Widget> rows) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                rows[i],
              ],
            ],
          ),
        );

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Backup & restore',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Text(
            'Save your library to a file, and bring it back any time.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                color: scheme.onSurface,
                size: 22,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  "Audio files aren't backed up, only your library data. "
                  'Songs stay on your device.',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        groupHeader('MANUAL'),
        groupCard([
          ListTile(
            enabled: !_busy,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Create backup',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Save a backup file to a location you choose'),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: _busy ? null : _createBackup,
          ),
          ListTile(
            enabled: !_busy,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Restore from backup',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Merge data from a backup file into the app'),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: _busy ? null : _restoreFromBackup,
          ),
        ]),
        groupHeader('AUTOMATIC'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Automatic backups',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Periodically save a backup to a folder'),
            value: autoEnabled,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(
                backupInterval: value ? _lastActiveInterval : 'off',
              ),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: autoEnabled ? 1.0 : 0.45,
            child: InkWell(
              onTap: autoEnabled
                  ? () async {
                      final picked = await showBackupFrequencySheet(
                        context,
                        current: settings.backupInterval,
                      );
                      if (picked != null) {
                        _lastActiveInterval = picked;
                        controller
                            .update((s) => s.copyWith(backupInterval: picked));
                      }
                    }
                  : null,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Backup frequency',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      frequencyLabel,
                      style: text.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: autoEnabled ? 1.0 : 0.45,
            child: ListTile(
              enabled: autoEnabled,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              title: const Text(
                'Backup folder',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                settings.backupFolder == null || settings.backupFolder!.isEmpty
                    ? 'Not set'
                    : settings.backupFolder!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onTap: autoEnabled
                  ? () async {
                      final chosen = await pickFolderDialog(
                        context,
                        title: 'Backup folder',
                      );
                      if (chosen == null || chosen.isEmpty) return;
                      controller.update((s) => s.copyWith(backupFolder: chosen));
                    }
                  : null,
            ),
          ),
        ]),
      ],
    );
  }
}

/// Oto Music's backup frequency bottom sheet (`Daily`, `Weekly`, `Monthly`).
Future<String?> showBackupFrequencySheet(
  BuildContext context, {
  required String current,
}) {
  const options = <(String key, String label)>[
    ('daily', 'Daily'),
    ('weekly', 'Weekly'),
    ('monthly', 'Monthly'),
  ];
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final text = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
                child: Text(
                  'Backup frequency',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final option in options) ...[
                Material(
                  color: option.$1 == current
                      ? scheme.primary.withValues(alpha: 0.24)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(sheetContext, option.$1),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Text(
                        option.$2,
                        style: text.titleMedium?.copyWith(
                          fontWeight: option.$1 == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      );
    },
  );
}
