import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import 'widgets_preview_page.dart';

/// Oto Music's "Customization" sub-settings screen (`C6287`).
class CustomizationSettingsBody extends ConsumerWidget {
  const CustomizationSettingsBody({super.key});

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

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Customization',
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
            'Tailor what you see on the home and details screens.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupHeader('HOME'),
        groupCard([
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Manage bottom tabs',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Reorder and set visibility of bottom tabs',
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: () => showTabBarEditorSheet(context, ref),
          ),
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Manage home rows',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Reorder or hide sections shown on the home tab',
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: () => showHomeRowsEditorSheet(context, ref),
          ),
        ]),
        groupHeader('DETAILS'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Show See all button',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Show or hide See all button in details page.',
            ),
            value: settings.showSeeAllButton,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(showSeeAllButton: value),
            ),
          ),
        ]),
        groupHeader('MORE'),
        groupCard([
          ListTile(
            leading: const Icon(Icons.widgets_outlined),
            title: const Text('Home screen widgets'),
            subtitle: const Text('Preview all 7 styles and pin to launcher'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push(WidgetsPreviewPage.routeName),
          ),
          ListTile(
            leading: const Icon(Icons.dashboard_customize_outlined),
            title: const Text('Shortcut categories'),
            subtitle: Text(
              settings.shortcutCategories.isEmpty
                  ? 'No rows'
                  : settings.shortcutCategories
                      .map((c) => c.name)
                      .join(' · '),
              maxLines: 2,
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/shortcut-categories'),
          ),
          ListTile(
            title: const Text('Grid size'),
            subtitle: Text('${settings.gridCount} columns'),
            trailing: SizedBox(
              width: 160,
              child: Slider(
                value: settings.gridCount.toDouble().clamp(2, 5),
                min: 2,
                max: 5,
                divisions: 3,
                label: '${settings.gridCount}',
                onChanged: (value) => controller.update(
                  (s) => s.copyWith(gridCount: value.round()),
                ),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

const _tabMeta = <String, (String, IconData)>{
  'home': ('Home', Icons.home_rounded),
  'albums': ('Albums', Icons.album_rounded),
  'songs': ('Songs', Icons.music_note_rounded),
  'playlists': ('Playlists', Icons.queue_music_rounded),
  'artists': ('Artists', Icons.person_rounded),
  'genres': ('Genres', Icons.category_rounded),
  'folders': ('Folders', Icons.folder_rounded),
};

/// Oto Music's "Tab bar" slot-based bottom-tab editor sheet.
Future<void> showTabBarEditorSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = List<String>.of(ref.read(settingsProvider).bottomNavItems);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      var active = List<String>.of(current);
      return StatefulBuilder(
        builder: (context, setState) {
          final scheme = Theme.of(context).colorScheme;
          final text = Theme.of(context).textTheme;
          final available = [
            for (final key in _tabMeta.keys)
              if (!active.contains(key)) key,
          ];
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tab bar',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Five fit at the bottom of every screen. Drag to reorder. '
                    'Tap − to hide, + to show.',
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Text(
                        'IN YOUR BAR',
                        style: text.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${active.length}/5',
                        style: text.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: ReorderableListView.builder(
                        shrinkWrap: true,
                        buildDefaultDragHandles: false,
                        itemCount: active.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final target =
                                newIndex > oldIndex ? newIndex - 1 : newIndex;
                            final item = active.removeAt(oldIndex);
                            active.insert(target, item);
                          });
                        },
                        itemBuilder: (context, index) {
                          final key = active[index];
                          final meta =
                              _tabMeta[key] ?? (key, Icons.tab_rounded);
                          return _SlotRow(
                            key: ValueKey('tab-$key'),
                            index: index,
                            icon: meta.$2,
                            title: meta.$1,
                            canRemove: active.length > 1,
                            onRemove: () =>
                                setState(() => active.removeAt(index)),
                          );
                        },
                      ),
                    ),
                  ),
                  if (available.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      'AVAILABLE',
                      style: text.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final key in available)
                          _AvailableChip(
                            icon: _tabMeta[key]!.$2,
                            label: _tabMeta[key]!.$1,
                            onTap: active.length >= 5
                                ? null
                                : () => setState(() => active.add(key)),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonal(
                          onPressed: () => Navigator.pop(sheetContext),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            ref.read(settingsProvider.notifier).update(
                                  (s) => s.copyWith(bottomNavItems: active),
                                );
                            Navigator.pop(sheetContext);
                          },
                          child: const Text('Save'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

/// Oto Music's "Home rows" slot-based editor sheet.
Future<void> showHomeRowsEditorSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = List<HomeRowKind>.of(ref.read(settingsProvider).homeRows);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      var active = List<HomeRowKind>.of(current);
      return StatefulBuilder(
        builder: (context, setState) {
          final scheme = Theme.of(context).colorScheme;
          final text = Theme.of(context).textTheme;
          final available = [
            for (final kind in HomeRowKind.values)
              if (!active.contains(kind)) kind,
          ];
          return DraggableScrollableSheet(
            initialChildSize: 0.78,
            minChildSize: 0.5,
            maxChildSize: 0.94,
            expand: false,
            builder: (context, scrollController) => SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Home rows',
                      style: text.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Drag to reorder. Tap − to hide, + to show. Keep at least one row.',
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'IN YOUR HOME',
                      style: text.labelMedium?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: ReorderableListView.builder(
                        scrollController: scrollController,
                        buildDefaultDragHandles: false,
                        itemCount: active.length,
                        onReorder: (oldIndex, newIndex) {
                          setState(() {
                            final target =
                                newIndex > oldIndex ? newIndex - 1 : newIndex;
                            final item = active.removeAt(oldIndex);
                            active.insert(target, item);
                          });
                        },
                        itemBuilder: (context, index) {
                          final kind = active[index];
                          final isFirst = index == 0;
                          final isLast = index == active.length - 1;
                          return Container(
                            key: ValueKey('row-${kind.name}'),
                            decoration: BoxDecoration(
                              border: Border(
                                left: BorderSide(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.45),
                                ),
                                right: BorderSide(
                                  color: scheme.outlineVariant
                                      .withValues(alpha: 0.45),
                                ),
                                top: isFirst
                                    ? BorderSide(
                                        color: scheme.outlineVariant
                                            .withValues(alpha: 0.45),
                                      )
                                    : BorderSide.none,
                                bottom: isLast
                                    ? BorderSide(
                                        color: scheme.outlineVariant
                                            .withValues(alpha: 0.45),
                                      )
                                    : BorderSide.none,
                              ),
                              borderRadius: BorderRadius.vertical(
                                top: isFirst
                                    ? const Radius.circular(20)
                                    : Radius.zero,
                                bottom: isLast
                                    ? const Radius.circular(20)
                                    : Radius.zero,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: _SlotRow(
                              index: index,
                              icon: _iconForRow(kind),
                              title: kind.label,
                              canRemove: active.length > 1,
                              onRemove: () =>
                                  setState(() => active.removeAt(index)),
                            ),
                          );
                        },
                        footer: available.isEmpty
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(top: 16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'AVAILABLE',
                                      style: text.labelMedium?.copyWith(
                                        color: scheme.onSurfaceVariant,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.1,
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 8,
                                      children: [
                                        for (final kind in available)
                                          _AvailableChip(
                                            icon: _iconForRow(kind),
                                            label: kind.label,
                                            onTap: () => setState(
                                              () => active.add(kind),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () => Navigator.pop(sheetContext),
                            child: const Text('Cancel'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () {
                              ref.read(settingsProvider.notifier).update(
                                    (s) => s.copyWith(homeRows: active),
                                  );
                              Navigator.pop(sheetContext);
                            },
                            child: const Text('Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
}

IconData _iconForRow(HomeRowKind kind) => switch (kind) {
      HomeRowKind.shortcuts => Icons.grid_view_rounded,
      HomeRowKind.pinned => Icons.push_pin_rounded,
      HomeRowKind.dailyMixes => Icons.auto_awesome_rounded,
      HomeRowKind.hiddenGems => Icons.star_border_rounded,
      HomeRowKind.onRepeatSongs => Icons.repeat_rounded,
      HomeRowKind.topSongs ||
      HomeRowKind.topAlbums ||
      HomeRowKind.topArtists =>
        Icons.star_outline_rounded,
      HomeRowKind.forgottenAlbums ||
      HomeRowKind.forgottenArtists =>
        Icons.history_rounded,
      HomeRowKind.recentSongs => Icons.music_note_rounded,
      HomeRowKind.recentAlbums => Icons.album_rounded,
      HomeRowKind.forgotten => Icons.history_rounded,
      HomeRowKind.artists ||
      HomeRowKind.trendingArtists =>
        Icons.person_rounded,
      HomeRowKind.favorites => Icons.favorite_rounded,
      HomeRowKind.listeningStats => Icons.bar_chart_rounded,
      _ => Icons.queue_music_rounded,
    };

class _SlotRow extends StatelessWidget {
  const _SlotRow({
    super.key,
    required this.index,
    required this.icon,
    required this.title,
    required this.canRemove,
    required this.onRemove,
  });

  final int index;
  final IconData icon;
  final String title;
  final bool canRemove;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final slot = (index + 1).toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (index > 0)
          Divider(
            height: 1,
            thickness: 1,
            color: scheme.outlineVariant.withValues(alpha: 0.3),
          ),
        ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          leading: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: scheme.primary),
          ),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            'Slot $slot',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Icon(
                    Icons.drag_indicator_rounded,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Material(
                color: scheme.surfaceContainerHighest,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: IconButton(
                  tooltip: 'Hide',
                  constraints:
                      const BoxConstraints.tightFor(width: 32, height: 32),
                  padding: EdgeInsets.zero,
                  iconSize: 18,
                  onPressed: canRemove ? onRemove : null,
                  icon: const Icon(Icons.remove_rounded),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AvailableChip extends StatelessWidget {
  const _AvailableChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: StadiumBorder(
        side: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(
                label,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
              ),
              const SizedBox(width: 8),
              CircleAvatar(
                radius: 11,
                backgroundColor: scheme.primary,
                child: Icon(Icons.add_rounded, size: 15, color: scheme.onPrimary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
