import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import 'settings_page.dart' show pickFolderDialog;

/// Oto Music's "Playlists" sub-settings screen.
class PlaylistsSettingsBody extends ConsumerWidget {
  const PlaylistsSettingsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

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

    final exportPath = settings.playlistExportPath;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Playlists',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Text(
            'Where exported playlists are saved, and how recent counts are sliced.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupCard([
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            title: const Text(
              'Playlist export path',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              exportPath == null || exportPath.isEmpty ? 'Not set' : exportPath,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (exportPath != null && exportPath.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear export path',
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => controller.update(
                      (s) => s.copyWith(clearPlaylistExportPath: true),
                    ),
                  ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
            onTap: () async {
              final chosen = await pickFolderDialog(
                context,
                title: 'Playlist export path',
              );
              if (chosen == null || chosen.isEmpty) return;
              controller.update((s) => s.copyWith(playlistExportPath: chosen));
            },
          ),
          _IntervalRow(
            title: 'Last added playlist interval',
            value: settings.recentlyAddedCutoff.label,
            onTap: () async {
              final picked = await showPlaylistIntervalSheet(
                context,
                title: 'Last added playlist interval',
                current: settings.recentlyAddedCutoff,
              );
              if (picked != null) {
                controller.update((s) => s.copyWith(recentlyAddedCutoff: picked));
              }
            },
          ),
          _IntervalRow(
            title: 'Recently played playlist interval',
            value: settings.recentlyPlayedCutoff.label,
            onTap: () async {
              final picked = await showPlaylistIntervalSheet(
                context,
                title: 'Recently played playlist interval',
                current: settings.recentlyPlayedCutoff,
              );
              if (picked != null) {
                controller
                    .update((s) => s.copyWith(recentlyPlayedCutoff: picked));
              }
            },
          ),
        ]),
      ],
    );
  }
}

class _IntervalRow extends StatelessWidget {
  const _IntervalRow({
    required this.title,
    required this.value,
    required this.onTap,
  });

  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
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
    );
  }
}

/// Oto Music's interval selector bottom sheet (`Today`, `This week`, ...).
Future<LibraryCutOff?> showPlaylistIntervalSheet(
  BuildContext context, {
  required String title,
  required LibraryCutOff current,
}) {
  return showModalBottomSheet<LibraryCutOff>(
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
                  title,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final cutoff in LibraryCutOff.values) ...[
                Material(
                  color: cutoff == current
                      ? scheme.primary.withValues(alpha: 0.24)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(sheetContext, cutoff),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Text(
                        cutoff.label,
                        style: text.titleMedium?.copyWith(
                          fontWeight: cutoff == current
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
