import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/library_providers.dart';
import 'settings_page.dart' show pickFolderDialog;

const _presetArtistWords = <String>[
  'feat.',
  'ft.',
  'vs.',
  'x',
  'and',
  'with',
];

const _artistPreviewSample =
    'Vishal & Shekhar, Shreya Ghoshal, Amanat Ali, Vishal Dadlani, Raja Hasan';
const _genrePreviewSample =
    'anime, j-pop, j-rock, vocaloid, japanese indie';

/// Oto Music's "Library" sub-settings screen.
class LibrarySettingsBody extends ConsumerWidget {
  const LibrarySettingsBody({super.key});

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

    final artistsEnabled = settings.multipleArtistsSupport;
    final genresEnabled = settings.multipleGenresSupport;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Library',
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
            'What surfaces in your library, and how artists and genres are grouped.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupHeader('MULTIPLE ARTISTS'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Multiple artists support',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Split artist and album-artist tags with (, & ;) separators.',
            ),
            value: artistsEnabled,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(multipleArtistsSupport: value),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: artistsEnabled ? 1.0 : 0.45,
            child: ListTile(
              enabled: artistsEnabled,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              title: const Text(
                'Symbols to split artists',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Add separators based on which artists will be split',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onTap: artistsEnabled
                  ? () => showSplitSymbolsSheet(context, ref, isArtists: true)
                  : null,
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: artistsEnabled ? 1.0 : 0.45,
            child: SwitchListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              title: const Text(
                'Always navigate to first artist',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'When go to artist option is clicked, always navigate to the first artist',
              ),
              value: settings.alwaysNavigateToFirstArtist,
              onChanged: artistsEnabled
                  ? (value) => controller.update(
                        (s) => s.copyWith(alwaysNavigateToFirstArtist: value),
                      )
                  : null,
            ),
          ),
        ]),
        groupHeader('MULTIPLE GENRES'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Multiple genres support',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Split genre tags with (, & ;) separators.',
            ),
            value: genresEnabled,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(multipleGenresSupport: value),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: genresEnabled ? 1.0 : 0.45,
            child: ListTile(
              enabled: genresEnabled,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              title: const Text(
                'Symbols to split genres',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text(
                'Add separators based on which genres will be split',
              ),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onTap: genresEnabled
                  ? () => showSplitSymbolsSheet(context, ref, isArtists: false)
                  : null,
            ),
          ),
        ]),
        groupHeader('FILTER'),
        groupCard([
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Blacklist',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Songs from the blacklisted folders will be hidden from your library',
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: () => showHiddenFoldersSheet(context, ref),
          ),
          _DurationRangeTile(
            minDurationMs: settings.minDurationMs,
            maxDurationMs: settings.maxDurationMs,
            onChanged: (minMs, maxMs) => controller.update(
              (s) => s.copyWith(minDurationMs: minMs, maxDurationMs: maxMs),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Oto Music's "Where do we split?" bottom sheet for artist and genre symbols.
Future<void> showSplitSymbolsSheet(
  BuildContext context,
  WidgetRef ref, {
  required bool isArtists,
}) async {
  final currentDelimiters = ref.read(settingsProvider).delimiters;
  final initialRaw =
      isArtists ? currentDelimiters.artists : currentDelimiters.genres;
  final initialSymbols = TagDelimiters(artists: initialRaw).artistTokens;
  final initialWords = List<String>.of(currentDelimiters.artistWords);

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      var symbols = List<String>.of(initialSymbols);
      var words = List<String>.of(initialWords);

      return StatefulBuilder(
        builder: (context, setState) {
          final scheme = Theme.of(context).colorScheme;
          final text = Theme.of(context).textTheme;
          final sample =
              isArtists ? _artistPreviewSample : _genrePreviewSample;
          final segments = splitWithSeparators(
            sample,
            tokens: symbols,
            words: isArtists ? words : const [],
          );
          final countLabel = isArtists
              ? '${segments.length} ARTIST${segments.length == 1 ? '' : 'S'}'
              : '${segments.length} GENRE${segments.length == 1 ? '' : 'S'}';
          final allWordOptions = <String>{
            ..._presetArtistWords,
            ...words,
          }.toList();

          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isArtists ? 'ARTISTS' : 'GENRES',
                    style: text.labelMedium?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Where do we split?',
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLowest,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: scheme.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'PREVIEW',
                              style: text.labelSmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              countLabel,
                              style: text.labelSmall?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.0,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '"$sample"',
                          style: text.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontFamily: 'monospace',
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            for (final seg in segments) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 11,
                                  vertical: 5,
                                ),
                                decoration: ShapeDecoration(
                                  color: scheme.primary.withValues(alpha: 0.24),
                                  shape: const StadiumBorder(),
                                ),
                                child: Text(
                                  seg.text,
                                  style: text.labelMedium?.copyWith(
                                    color: scheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              if (seg.separator != null &&
                                  seg.separator!.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                  ),
                                  child: Text(
                                    seg.separator!,
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'SYMBOLS',
                    style: text.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final symbol in symbols)
                        _SymbolTile(
                          symbol: symbol,
                          onRemove: () =>
                              setState(() => symbols.remove(symbol)),
                        ),
                      _AddSymbolTile(
                        onTap: () async {
                          final added = await _promptSingleSymbol(context);
                          if (added == null || added.isEmpty) return;
                          setState(() {
                            for (final ch in added.split('')) {
                              if (ch.trim().isNotEmpty &&
                                  !symbols.contains(ch)) {
                                symbols.add(ch);
                              }
                            }
                          });
                        },
                      ),
                    ],
                  ),
                  if (isArtists) ...[
                    const SizedBox(height: 18),
                    Text(
                      'WORDS',
                      style: text.labelMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final word in allWordOptions)
                          _WordChip(
                            word: word,
                            active: words.any(
                              (w) => w.toLowerCase() == word.toLowerCase(),
                            ),
                            onTap: () {
                              setState(() {
                                final existingIndex = words.indexWhere(
                                  (w) => w.toLowerCase() == word.toLowerCase(),
                                );
                                if (existingIndex >= 0) {
                                  words.removeAt(existingIndex);
                                } else {
                                  words.add(word);
                                }
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r'\',
                            style: text.titleMedium?.copyWith(
                              color: scheme.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              r'In your music tag, put \ before any symbol '
                              r"(like AC\/DC) and we won't split that name.",
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  _SheetFooterButtons(
                    confirmLabel: 'Save',
                    onCancel: () => Navigator.pop(sheetContext),
                    onConfirm: () {
                      final joined = symbols.join();
                      ref.read(settingsProvider.notifier).update(
                            (s) => s.copyWith(
                              delimiters: isArtists
                                  ? s.delimiters.copyWith(
                                      artists: joined,
                                      artistWords: words,
                                    )
                                  : s.delimiters.copyWith(genres: joined),
                            ),
                          );
                      Navigator.pop(sheetContext);
                    },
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

Future<String?> _promptSingleSymbol(BuildContext context) async {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Add separator symbol'),
      content: TextField(
        controller: controller,
        autofocus: true,
        maxLength: 3,
        decoration: const InputDecoration(
          hintText: 'e.g. | or +',
        ),
        onSubmitted: (value) => Navigator.pop(ctx, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, controller.text.trim()),
          child: const Text('Add'),
        ),
      ],
    ),
  );
}

/// Oto Music's "Hidden folders" bottom sheet for managing blacklisted folders.
Future<void> showHiddenFoldersSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => const _HiddenFoldersSheetBody(),
  );
}

class _HiddenFoldersSheetBody extends ConsumerStatefulWidget {
  const _HiddenFoldersSheetBody();

  @override
  ConsumerState<_HiddenFoldersSheetBody> createState() =>
      _HiddenFoldersSheetBodyState();
}

class _HiddenFoldersSheetBodyState
    extends ConsumerState<_HiddenFoldersSheetBody> {
  late List<String> _folders;
  late Set<String> _initialFolders;
  bool _initialized = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final folderRules = ref.watch(folderRulesProvider).valueOrNull ?? const {};
    final dbBlacklistedFolders = {
      for (final entry in folderRules.entries)
        if (entry.value) entry.key,
    };
    final blacklistedSongs =
        (ref.watch(blacklistedSongsProvider).valueOrNull ?? const <String>{})
            .toList()
          ..sort();

    if (!_initialized) {
      final combined = <String>{
        ...settings.excludedFolders,
        ...dbBlacklistedFolders,
      }.toList()
        ..sort();
      _folders = combined;
      _initialFolders = combined.toSet();
      _initialized = true;
    }

    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hiddenSongCount = blacklistedSongs.length;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'FILTERS',
                        style: text.labelMedium?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Hidden folders',
                        style: text.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '$hiddenSongCount',
                      style: text.titleLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    Text(
                      'SONGS',
                      style: text.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              "Songs inside these paths won't appear anywhere in your library.",
              style: text.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'ADD FOLDER',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(height: 10),
            _DashedBorderBox(
              borderRadius: 20,
              color: scheme.outlineVariant.withValues(alpha: 0.7),
              child: InkWell(
                borderRadius: BorderRadius.circular(20),
                onTap: () async {
                  final chosen = await pickFolderDialog(
                    context,
                    title: 'Blacklist folder',
                  );
                  if (chosen == null || chosen.isEmpty) return;
                  final normalized = p.normalize(chosen);
                  if (!mounted) return;
                  setState(() {
                    if (!_folders.contains(normalized) &&
                        !_folders.contains(chosen)) {
                      _folders = [..._folders, normalized]..sort();
                    }
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: scheme.primary.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          Icons.add_rounded,
                          color: scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Choose folder',
                              style: text.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Pick a folder. Everything below it (subfolders included) gets muted.',
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_folders.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'HIDDEN FOLDERS',
                style: text.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < _folders.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: scheme.outlineVariant.withValues(alpha: 0.3),
                        ),
                      ListTile(
                        leading: const Icon(Icons.folder_off_rounded),
                        title: Text(
                          p.basename(_folders[i]).isEmpty
                              ? _folders[i]
                              : p.basename(_folders[i]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          _folders[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove from blacklist',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () {
                            setState(() {
                              _folders = List<String>.of(_folders)
                                ..removeAt(i);
                            });
                          },
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            if (blacklistedSongs.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'BLACKLISTED SONGS',
                style: text.labelMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(18),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < blacklistedSongs.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          thickness: 1,
                          color: scheme.outlineVariant.withValues(alpha: 0.3),
                        ),
                      ListTile(
                        leading: const Icon(Icons.music_off_rounded),
                        title: Text(
                          p.basename(blacklistedSongs[i]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          p.dirname(blacklistedSongs[i]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: IconButton(
                          tooltip: 'Restore song',
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => ref
                              .read(libraryActionsProvider)
                              .setSongBlacklisted(blacklistedSongs[i], false),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            _SheetFooterButtons(
              confirmLabel: 'Done',
              confirmEnabled: !_saving,
              onCancel: () => Navigator.pop(context),
              onConfirm: () async {
                setState(() => _saving = true);
                final actions = ref.read(libraryActionsProvider);
                final nextSet = _folders.map(p.normalize).toSet();
                final removed = _initialFolders
                    .where((f) => !nextSet.contains(p.normalize(f)))
                    .toList();
                final added = _folders
                    .where((f) => !_initialFolders.contains(f))
                    .toList();

                ref.read(settingsProvider.notifier).update(
                      (s) => s.copyWith(excludedFolders: nextSet.toList()..sort()),
                    );
                for (final folder in removed) {
                  await actions.setFolderBlacklisted(folder, false);
                }
                for (final folder in added) {
                  await actions.setFolderBlacklisted(p.normalize(folder), true);
                }
                if (removed.isNotEmpty &&
                    removed.every((f) => !dbBlacklistedFolders.contains(f))) {
                  unawaited(ref.read(scanControllerProvider.notifier).scanAll());
                }
                if (context.mounted) Navigator.pop(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _DurationRangeTile extends StatelessWidget {
  const _DurationRangeTile({
    required this.minDurationMs,
    required this.maxDurationMs,
    required this.onChanged,
  });

  final int minDurationMs;
  final int maxDurationMs;
  final void Function(int minMs, int maxMs) onChanged;

  static const _ticks = <(double pos, int ms, String label)>[
    (0.00, 0, 'OFF'),
    (0.25, 60 * 1000, '1m'),
    (0.50, 5 * 60 * 1000, '5m'),
    (0.75, 60 * 60 * 1000, '1h'),
    (1.00, 0, '∞'),
  ];

  static double _msToPos(int ms, {required bool isMax}) {
    if (ms <= 0) return isMax ? 1.0 : 0.0;
    if (ms <= 60 * 1000) {
      return 0.25 * (ms / (60 * 1000));
    }
    if (ms <= 5 * 60 * 1000) {
      return 0.25 + 0.25 * ((ms - 60 * 1000) / (4 * 60 * 1000));
    }
    if (ms <= 60 * 60 * 1000) {
      return 0.50 + 0.25 * ((ms - 5 * 60 * 1000) / (55 * 60 * 1000));
    }
    return 0.75 +
        0.25 * (((ms - 60 * 60 * 1000) / (60 * 60 * 1000)).clamp(0.0, 1.0));
  }

  static int _posToMs(double pos, {required bool isMax}) {
    if (pos <= 0.02) return isMax ? 10 * 1000 : 0;
    if (pos >= 0.98) return isMax ? 0 : 2 * 60 * 60 * 1000;
    if (pos <= 0.25) {
      return ((pos / 0.25) * 60 * 1000).round();
    }
    if (pos <= 0.50) {
      return (60 * 1000 + ((pos - 0.25) / 0.25) * 4 * 60 * 1000).round();
    }
    if (pos <= 0.75) {
      return (5 * 60 * 1000 + ((pos - 0.50) / 0.25) * 55 * 60 * 1000).round();
    }
    return (60 * 60 * 1000 + ((pos - 0.75) / 0.25) * 60 * 60 * 1000).round();
  }

  static String _formatMs(int ms) {
    final sec = (ms / 1000).round();
    if (sec < 60) return '${sec}s';
    final min = sec ~/ 60;
    if (min < 60) return '${min}m';
    final hr = min ~/ 60;
    final remMin = min % 60;
    return remMin == 0 ? '${hr}h' : '${hr}h ${remMin}m';
  }

  String get _statusLabel {
    if (minDurationMs <= 0 && maxDurationMs <= 0) return 'off';
    final minText = minDurationMs <= 0 ? '0s' : _formatMs(minDurationMs);
    final maxText = maxDurationMs <= 0 ? '∞' : _formatMs(maxDurationMs);
    return '$minText – $maxText';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final start = _msToPos(minDurationMs, isMax: false);
    final end = _msToPos(maxDurationMs, isMax: true).clamp(start + 0.04, 1.0);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Duration range',
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              Text(
                _statusLabel,
                style: text.bodyMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Hide songs outside this duration. Drag either thumb; pull the right one to ∞ for no upper limit.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 8,
              activeTrackColor: scheme.primary,
              inactiveTrackColor: scheme.surfaceContainerHighest,
              rangeThumbShape: const _BarRangeSliderThumbShape(),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: RangeSlider(
              values: RangeValues(start, end),
              onChanged: (values) {
                final clampedStart = values.start.clamp(0.0, 0.94);
                final clampedEnd =
                    values.end.clamp(clampedStart + 0.04, 1.0);
                final nextMin = _posToMs(clampedStart, isMax: false);
                final nextMax = _posToMs(clampedEnd, isMax: true);
                onChanged(nextMin, nextMax);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final tick in _ticks)
                  Text(
                    tick.$3,
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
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

class _BarRangeSliderThumbShape extends RangeSliderThumbShape {
  const _BarRangeSliderThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(6, 26);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    bool isDiscrete = false,
    bool isEnabled = false,
    bool? isOnTop,
    TextDirection? textDirection,
    required SliderThemeData sliderTheme,
    Thumb? thumb,
    bool? isPressed,
  }) {
    final paint = Paint()
      ..color = sliderTheme.activeTrackColor ?? Colors.white
      ..style = PaintingStyle.fill;
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 5, height: 24),
      const Radius.circular(3),
    );
    context.canvas.drawRRect(rect, paint);
  }
}

class _SymbolTile extends StatelessWidget {
  const _SymbolTile({
    required this.symbol,
    required this.onRemove,
  });

  final String symbol;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.24),
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.center,
          child: Text(
            symbol,
            style: text.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Positioned(
          top: -4,
          right: -4,
          child: Material(
            color: scheme.surfaceContainerLowest,
            shape: CircleBorder(
              side: BorderSide(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onRemove,
              child: const SizedBox(
                width: 22,
                height: 22,
                child: Icon(Icons.close_rounded, size: 13),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _AddSymbolTile extends StatelessWidget {
  const _AddSymbolTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _DashedBorderBox(
      borderRadius: 20,
      color: scheme.outlineVariant.withValues(alpha: 0.7),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: const SizedBox(
          width: 60,
          height: 60,
          child: Icon(Icons.add_rounded, size: 22),
        ),
      ),
    );
  }
}

class _WordChip extends StatelessWidget {
  const _WordChip({
    required this.word,
    required this.active,
    required this.onTap,
  });

  final String word;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    if (active) {
      return Material(
        color: scheme.primary.withValues(alpha: 0.24),
        shape: const StadiumBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  word,
                  style: text.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.close_rounded, size: 14),
              ],
            ),
          ),
        ),
      );
    }

    return _DashedBorderBox(
      borderRadius: 999,
      color: scheme.outlineVariant.withValues(alpha: 0.7),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Text(
            word,
            style: text.labelLarge?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetFooterButtons extends StatelessWidget {
  const _SheetFooterButtons({
    required this.confirmLabel,
    required this.onCancel,
    required this.onConfirm,
    this.confirmEnabled = true,
  });

  final String confirmLabel;
  final VoidCallback onCancel;
  final VoidCallback onConfirm;
  final bool confirmEnabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Expanded(
          child: FilledButton.tonal(
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(vertical: 14),
              backgroundColor: scheme.surfaceContainerHighest,
            ),
            onPressed: onCancel,
            child: const Text('Cancel'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FilledButton(
            style: FilledButton.styleFrom(
              shape: const StadiumBorder(),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: confirmEnabled ? onConfirm : null,
            child: Text(confirmLabel),
          ),
        ),
      ],
    );
  }
}

class _DashedBorderBox extends StatelessWidget {
  const _DashedBorderBox({
    required this.borderRadius,
    required this.color,
    required this.child,
  });

  final double borderRadius;
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashedBorderPainter(
        borderRadius: borderRadius,
        color: color,
      ),
      child: child,
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.borderRadius,
    required this.color,
  });

  final double borderRadius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(borderRadius),
    );
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const dashWidth = 4.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = (distance + dashWidth).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius || oldDelegate.color != color;
}
