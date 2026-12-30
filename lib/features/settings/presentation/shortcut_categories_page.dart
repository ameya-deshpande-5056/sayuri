import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/settings/shortcut_categories.dart';
import '../../../core/widgets/common.dart';

/// Groups the home shortcuts into named rows (G14).
///
/// Categories can be created, renamed, reordered and deleted here, and each one
/// picks its own shortcuts; the home feed draws them in this order.
class ShortcutCategoriesPage extends ConsumerWidget {
  const ShortcutCategoriesPage({super.key});

  static const routeName = '/shortcut-categories';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final categories = ref.watch(settingsProvider).shortcutCategories;
    final controller = ref.watch(settingsProvider.notifier);
    void update(AppSettings Function(AppSettings settings) transform) =>
        controller.update(transform);

    Future<void> add() async {
      final name = await _promptName(context, initial: 'New category');
      if (name == null || name.trim().isEmpty) return;
      update(
        (settings) => settings.copyWith(
          shortcutCategories: [
            ...settings.shortcutCategories,
            ShortcutCategory(
              id: newCategoryId(settings.shortcutCategories, DateTime.now()),
              name: name.trim(),
              shortcuts: const [HomeShortcut.shuffle],
            ),
          ],
        ),
      );
    }

    Future<void> rename(ShortcutCategory category) async {
      final name = await _promptName(context, initial: category.name);
      if (name == null || name.trim().isEmpty) return;
      update(
        (settings) => settings.copyWith(
          shortcutCategories: [
            for (final entry in settings.shortcutCategories)
              entry.id == category.id
                  ? entry.copyWith(name: name.trim())
                  : entry,
          ],
        ),
      );
    }

    Future<void> editShortcuts(ShortcutCategory category) async {
      final picked = await showDialog<List<HomeShortcut>>(
        context: context,
        builder: (context) => _ShortcutPicker(selected: category.shortcuts),
      );
      if (picked == null) return;
      update(
        (settings) => settings.copyWith(
          shortcutCategories: [
            for (final entry in settings.shortcutCategories)
              entry.id == category.id
                  ? entry.copyWith(shortcuts: picked)
                  : entry,
          ],
        ),
      );
    }

    void move(int index, int delta) => update(
          (settings) => settings.copyWith(
            shortcutCategories:
                moveItem(settings.shortcutCategories, index, delta),
          ),
        );

    void remove(ShortcutCategory category) => update(
          (settings) => settings.copyWith(
            shortcutCategories: [
              for (final entry in settings.shortcutCategories)
                if (entry.id != category.id) entry,
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Shortcut categories')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: add,
        icon: const Icon(Icons.add_rounded),
        label: const Text('New category'),
      ),
      body: categories.isEmpty
          ? const EmptyState(
              icon: Icons.grid_view_rounded,
              title: 'No shortcut categories',
              message: 'Create a row of shortcuts for the home feed.',
            )
          : ReorderableListView.builder(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(bottom: 96),
              itemCount: categories.length,
              onReorder: (oldIndex, newIndex) {
                final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
                if (target == oldIndex) return;
                update((settings) {
                  final list = List<ShortcutCategory>.of(
                    settings.shortcutCategories,
                  );
                  final moved = list.removeAt(oldIndex);
                  list.insert(target, moved);
                  return settings.copyWith(shortcutCategories: list);
                });
              },
              itemBuilder: (context, i) {
                final category = categories[i];
                return ListTile(
                  key: ValueKey('shortcut-cat-${category.id}'),
                  title: Text(category.name),
                  subtitle: Text(
                    category.shortcuts.isEmpty
                        ? 'No shortcuts yet'
                        : category.shortcuts
                            .map((shortcut) => shortcut.label)
                            .join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      PopupMenuButton<String>(
                        tooltip: 'Edit category',
                        onSelected: (value) {
                          switch (value) {
                            case 'rename':
                              rename(category);
                            case 'shortcuts':
                              editShortcuts(category);
                            case 'up':
                              move(i, -1);
                            case 'down':
                              move(i, 1);
                            case 'delete':
                              remove(category);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'rename',
                            child: Text('Rename'),
                          ),
                          PopupMenuItem(
                            value: 'shortcuts',
                            child: Text('Choose shortcuts'),
                          ),
                          PopupMenuItem(value: 'up', child: Text('Move up')),
                          PopupMenuItem(
                            value: 'down',
                            child: Text('Move down'),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete'),
                          ),
                        ],
                      ),
                      ReorderableDragStartListener(
                        index: i,
                        child: const Padding(
                          padding: EdgeInsets.all(8),
                          child: Icon(Icons.drag_handle_rounded),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Asks for a category name; returns null when the dialog is dismissed.
Future<String?> _promptName(
  BuildContext context, {
  required String initial,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Category name'),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  return result;
}

/// Picks the shortcuts in a category; checked entries keep their order and
/// newly checked ones are appended, so the home row never reshuffles itself.
class _ShortcutPicker extends StatefulWidget {
  const _ShortcutPicker({required this.selected});

  final List<HomeShortcut> selected;

  @override
  State<_ShortcutPicker> createState() => _ShortcutPickerState();
}

class _ShortcutPickerState extends State<_ShortcutPicker> {
  late final List<HomeShortcut> _selected = List.of(widget.selected);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Shortcuts'),
      content: SizedBox(
        width: 360,
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final shortcut in HomeShortcut.values)
              CheckboxListTile(
                dense: true,
                value: _selected.contains(shortcut),
                title: Text(shortcut.label),
                subtitle: Text(shortcut.description),
                onChanged: (checked) => setState(() {
                  if (checked == true) {
                    if (!_selected.contains(shortcut)) _selected.add(shortcut);
                  } else {
                    _selected.remove(shortcut);
                  }
                }),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, List.of(_selected)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
