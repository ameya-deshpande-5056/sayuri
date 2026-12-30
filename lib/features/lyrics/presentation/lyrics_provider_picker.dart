import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../data/lyrics_providers.dart';

/// Human-readable summary of the active lyrics provider fallback chain.
String formatLyricsProvidersSummary(List<String> providerIds) {
  if (providerIds.isEmpty) return 'Default order';
  return providerIds.map(lyricsProviderLabel).join(' → ');
}

/// Opens a dialog to enable/disable and reorder online lyrics providers.
Future<void> showLyricsProviderPicker(
  BuildContext context,
  WidgetRef ref,
) async {
  final settings = ref.read(settingsProvider);
  final allIds = availableLyricsProviders.map((e) => e.$1).toList();
  final enabled = <String>[
    for (final id in settings.lyricsProviders)
      if (allIds.contains(id)) id,
  ];
  if (enabled.isEmpty) enabled.addAll(allIds);

  final result = await showDialog<List<String>>(
    context: context,
    builder: (dialogContext) {
      var active = List<String>.of(enabled);
      return StatefulBuilder(
        builder: (context, setState) {
          final ordered = <String>[
            ...active,
            for (final id in allIds)
              if (!active.contains(id)) id,
          ];
          return AlertDialog(
            title: const Text('Lyrics providers'),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Providers are queried in order when no local .lrc file exists. Drag the handle to reorder.',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ReorderableListView.builder(
                      shrinkWrap: true,
                      buildDefaultDragHandles: false,
                      itemCount: ordered.length,
                      onReorder: (oldIndex, newIndex) {
                        final target =
                            newIndex > oldIndex ? newIndex - 1 : newIndex;
                        final moved = ordered[oldIndex];
                        if (!active.contains(moved)) return;
                        setState(() {
                          final from = active.indexOf(moved);
                          final to = target.clamp(0, active.length - 1);
                          final item = active.removeAt(from);
                          active.insert(to, item);
                        });
                      },
                      itemBuilder: (context, index) {
                        final id = ordered[index];
                        final isOn = active.contains(id);
                        return Row(
                          key: ValueKey('lyrics-provider-$id'),
                          children: [
                            Expanded(
                              child: CheckboxListTile(
                                contentPadding: EdgeInsets.zero,
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                title: Text(lyricsProviderLabel(id)),
                                value: isOn,
                                onChanged: (checked) {
                                  setState(() {
                                    if (checked == true &&
                                        !active.contains(id)) {
                                      active.add(id);
                                    } else if (checked == false &&
                                        active.length > 1) {
                                      active.remove(id);
                                    }
                                  });
                                },
                              ),
                            ),
                            if (isOn)
                              ReorderableDragStartListener(
                                index: index,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(dialogContext, active),
                child: const Text('Save'),
              ),
            ],
          );
        },
      );
    },
  );

  if (result != null && result.isNotEmpty) {
    ref.read(settingsProvider.notifier).update(
          (s) => s.copyWith(lyricsProviders: result),
        );
  }
}
