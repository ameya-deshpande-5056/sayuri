import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';

/// Oto Music's "Images" sub-settings screen.
class ImagesSettingsBody extends ConsumerWidget {
  const ImagesSettingsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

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

    String modeLabel(MetadataDownloadMode mode) => switch (mode) {
          MetadataDownloadMode.always => 'Always',
          MetadataDownloadMode.onlyWifi => 'Only Wifi',
          MetadataDownloadMode.never => 'Never',
        };

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Images',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            'Album artwork, metadata downloads, and what shows on the lock screen.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupHeader('STORAGE'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Cache images',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Faster loading of images but will increase app size due to caching.',
            ),
            value: settings.cacheImages,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(cacheImages: value)),
          ),
        ]),
        groupHeader('METADATA'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Use MediaStore provided artwork',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Faster artwork loading time, but can show incorrect artwork',
            ),
            value: settings.useMediaStoreArtwork,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(useMediaStoreArtwork: value),
            ),
          ),
          InkWell(
            onTap: () async {
              final picked = await showAutoDownloadMetadataSheet(
                context,
                current: settings.metadataDownloadMode,
              );
              if (picked != null) {
                controller
                    .update((s) => s.copyWith(metadataDownloadMode: picked));
              }
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Auto download metadata',
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Auto download metadata(artist images, artist bio etc)',
                          style: text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    modeLabel(settings.metadataDownloadMode),
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ]),
        groupHeader('LOCKSCREEN'),
        Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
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
                  'Adds album art to the media notification and controls. '
                  'It may not appear on the lock screen itself on Android 11 and newer.',
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurface,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Lockscreen album art',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Show album art on the lockscreen'),
            value: settings.lockscreenArtwork,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(lockscreenArtwork: value)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Blur album cover',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Blur album art on the lockscreen'),
            value: settings.lockscreenBlur,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(lockscreenBlur: value)),
          ),
        ]),
      ],
    );
  }
}

/// Oto Music's "Auto download metadata" bottom sheet (`Always` / `Only Wifi` / `Never`).
Future<MetadataDownloadMode?> showAutoDownloadMetadataSheet(
  BuildContext context, {
  required MetadataDownloadMode current,
}) {
  String labelFor(MetadataDownloadMode mode) => switch (mode) {
        MetadataDownloadMode.always => 'Always',
        MetadataDownloadMode.onlyWifi => 'Only Wifi',
        MetadataDownloadMode.never => 'Never',
      };

  return showModalBottomSheet<MetadataDownloadMode>(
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
                  'Auto download metadata',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final mode in MetadataDownloadMode.values) ...[
                Material(
                  color: mode == current
                      ? scheme.primary.withValues(alpha: 0.24)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => Navigator.pop(sheetContext, mode),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Text(
                        labelFor(mode),
                        style: text.titleMedium?.copyWith(
                          fontWeight: mode == current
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
