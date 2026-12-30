import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import '../../lyrics/presentation/lyrics_provider_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/app_version.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../../l10n/l10n.dart';
import '../../library/data/library_providers.dart';
import 'audio_settings_section.dart';
import 'backup_settings_section.dart';
import 'customization_settings_section.dart';
import 'images_settings_section.dart';
import 'library_settings_section.dart';
import 'now_playing_settings_section.dart';
import 'playlists_settings_section.dart';
import 'themes_colors_section.dart';

/// The top-level settings list with a live in-settings search.
class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _searchFocus = FocusNode();

  static const _entries = <(String, String, String, _Section)>[
    ('Theme editor', 'Live preview of palette, contrast and layout', 'Themes & Colors', _Section.appearance),
    ('Theme mode', 'Light, dark or follow the system', 'Themes & Colors', _Section.appearance),
    ('Tonal variant', 'Tonal spot, vibrant, expressive and more', 'Themes & Colors', _Section.appearance),
    ('Contrast level', 'Standard, medium or high contrast', 'Themes & Colors', _Section.appearance),
    ('Accent colour', 'Hue, vibrant, monochrome or editorial', 'Themes & Colors', _Section.appearance),
    ('Dynamic colour', 'Match the wallpaper palette', 'Themes & Colors', _Section.appearance),
    ('AMOLED black', 'Pure black surfaces', 'Themes & Colors', _Section.appearance),
    ('Language', 'Follow the system or pick a language', 'Themes & Colors', _Section.appearance),
    ('Now playing theme', 'Default, blur, glow, editorial and more', 'Now playing', _Section.nowPlaying),
    ('Mini player controls', 'Show previous and next on the collapsed player', 'Now playing', _Section.nowPlaying),
    ('Lock screen artwork', 'Show or hide the cover on the lock screen', 'Now playing', _Section.nowPlaying),
    ('Lock screen blur', 'Blur the lock-screen cover', 'Now playing', _Section.nowPlaying),
    ('Online lyrics', 'Look up lyrics on LRCLIB, NetEase and Kugou', 'Now playing', _Section.nowPlaying),
    ('Lyrics size', 'Font scale for the lyrics view', 'Now playing', _Section.nowPlaying),
    ('Home screen widgets', 'Preview all 7 styles and pin to launcher', 'Customization', _Section.customization),
    ('Grid size', 'Columns for albums and artists', 'Customization', _Section.customization),
    ('Home rows', 'Choose and reorder the home feed', 'Customization', _Section.customization),
    ('Shortcut categories', 'Group and order the home shortcuts', 'Customization', _Section.customization),
    ('Bottom navigation', 'Show or hide library tabs', 'Customization', _Section.customization),
    ('Playback engine', 'System player or FFmpeg hi-res', 'Audio', _Section.playback),
    ('Gapless playback', 'Prepare the next track early', 'Audio', _Section.playback),
    ('Crossfade', 'Overlap the end of each track', 'Audio', _Section.playback),
    ('ReplayGain', 'Track or album normalisation', 'Audio', _Section.playback),
    ('Preamp', 'Adjust the ReplayGain target', 'Audio', _Section.playback),
    ('Preamp for untagged tracks', 'Match files without ReplayGain tags', 'Audio', _Section.playback),
    ('Lock pitch to speed', 'Turntable-style pitch with the speed slider', 'Audio', _Section.playback),
    ('Volume boost', 'Look-ahead limited output gain', 'Audio', _Section.playback),
    ('Reverb', 'Room, hall and plate reverb presets', 'Audio', _Section.playback),
    ('Keep shuffle', 'Keep the shuffle mode when a new queue starts', 'Audio', _Section.playback),
    ('Auto-play on headset', 'Resume when headphones or Bluetooth connect', 'Audio', _Section.playback),
    ('Pause on duck', 'Pause for notifications', 'Audio', _Section.playback),
    ('Speed and pitch', 'Change tempo without editing files', 'Audio', _Section.playback),
    ('Download metadata and artwork', 'Always, only on Wi-Fi or never', 'Images', _Section.tags),
    ('Use MediaStore provided artworks', 'Faster covers, possibly the wrong one', 'Images', _Section.tags),
    ('Crash reports', 'Store a diagnostic report for the next launch', 'About', _Section.about),
    ('Scan folders', 'Where Sayuri looks for music', 'Library', _Section.library),
    ('Excluded folders', 'Skip folders during scans', 'Library', _Section.library),
    ('Blacklisted songs', 'Songs hidden from the library', 'Library', _Section.library),
    ('Artist delimiters', 'Split “A, B” and “A & B”', 'Library', _Section.library),
    ('Genre delimiters', 'Split combined genre tags', 'Library', _Section.library),
    ('Duration filter', 'Hide very short or very long tracks', 'Library', _Section.library),
    ('Include singles', 'Show one-track albums in the album lists', 'Library', _Section.library),
    ('Rescan library', 'Re-read tags and artwork', 'Library', _Section.library),
    ('Smart playlist windows', 'How many days recently added and played cover', 'Playlists', _Section.playlists),
    ('Metadata providers', 'iTunes, Deezer, MusicBrainz, Cover Art, Wikidata', 'Images', _Section.tags),
    ('Download missing artwork', 'Fill album covers in the background', 'Images', _Section.tags),
    ('Last.fm key', 'Optional key for Last.fm lookups', 'Images', _Section.tags),
    ('Backup and restore', 'Versioned JSON backup of your library', 'Backup & restore', _Section.backup),
    ('What\'s new', 'Release notes for this build', 'About', _Section.about),
    ('About Sayuri', 'Version, licences and credits', 'About', _Section.about),
  ];

  @override
  void dispose() {
    _controller.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _controller.text.trim().toLowerCase();
    final filters = query.isEmpty
        ? const <(String, String, String, _Section)>[]
        : _entries
            .where((e) =>
                e.$1.toLowerCase().contains(query) ||
                e.$2.toLowerCase().contains(query) ||
                e.$3.toLowerCase().contains(query))
            .toList();

    Widget groupHeader(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.1,
                ),
          ),
        );

    Widget groupCard(List<_Section> sections) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < sections.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                _SectionTile(section: sections[i]),
              ],
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
            child: Text(
              l10nFor(context).settings,
              style: Theme.of(context).textTheme.headlineLarge?.copyWith(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.8,
                  ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
            child: Tooltip(
              message: 'Search settings',
              child: Material(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(28),
                clipBehavior: Clip.antiAlias,
                child: TextField(
                  controller: _controller,
                  focusNode: _searchFocus,
                  decoration: InputDecoration(
                    hintText: 'Find a setting',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Close search',
                            onPressed: () {
                              _controller.clear();
                              setState(() {});
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          ),
          if (query.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final entry in filters)
              ListTile(
                title: Text(entry.$1),
                subtitle: Text('${entry.$3} · ${entry.$2}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/settings/${entry.$4.slug}'),
              ),
            if (filters.isEmpty)
              const EmptyState(
                compact: true,
                icon: Icons.search_off_rounded,
                title: 'No settings match',
                message: 'Try “crossfade”, “theme” or “scan”.',
              ),
          ] else ...[
            groupHeader('LOOK & FEEL'),
            groupCard([
              _Section.appearance,
              _Section.nowPlaying,
              _Section.customization,
            ]),
            groupHeader('CONTENT'),
            groupCard([
              _Section.library,
              _Section.playlists,
              _Section.tags,
            ]),
            groupHeader('PLAYBACK'),
            groupCard([_Section.playback]),
            groupHeader('APP'),
            groupCard([
              _Section.backup,
              _Section.about,
            ]),
          ],
        ],
      ),
    );
  }
}

enum _Section {
  appearance('appearance', 'Themes & Colors', 'Change theme, accent color and highlight color', Icons.palette_outlined),
  nowPlaying('now-playing', 'Now playing', 'Themes, extra controls, display content, lockscreen', Icons.play_arrow_outlined),
  customization('customization', 'Customization', 'Home tabs, details page', Icons.tune_rounded),
  library('library', 'Library', 'Multiple artists and genres, Filters, navigation', Icons.category_outlined),
  playlists('playlists', 'Playlists', 'Recently added and recently played playlist duration, import and export', Icons.queue_music_rounded),
  tags('tags', 'Images', 'Enable image caching, metadata download etc', Icons.image_outlined),
  playback('playback', 'Audio', 'Fade audio, replay gain, gapless playback etc', Icons.music_note_outlined),
  backup('backup', 'Backup & restore', 'Save playlists, settings and history to a file', Icons.cloud_upload_outlined),
  about('about', 'About', 'App version, licenses and credits', Icons.info_outline_rounded);

  const _Section(this.slug, this.label, this.subtitle, this.icon);
  final String slug;
  final String label;
  final String subtitle;
  final IconData icon;
}

class _SectionTile extends StatelessWidget {
  const _SectionTile({required this.section});

  final _Section section;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(section.icon, size: 22),
      ),
      title: Text(
        section.label,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        section.subtitle,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: scheme.onSurfaceVariant,
      ),
      onTap: () => context.push('/settings/${section.slug}'),
    );
  }
}

/// The sub-settings screens, one per category.
class SettingsSectionPage extends ConsumerWidget {
  const SettingsSectionPage({super.key, required this.section});

  final String section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.watch(settingsProvider.notifier);
    void update(AppSettings Function(AppSettings) transform) =>
        controller.update(transform);

    final children = <Widget>[];
    switch (section) {
      case 'now-playing':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const NowPlayingSettingsBody(),
        );
      case 'customization':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const CustomizationSettingsBody(),
        );
      case 'playlists':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const PlaylistsSettingsBody(),
        );
      case 'appearance':
        children.add(const ThemesColorsBody());
      case 'playback':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const AudioSettingsBody(),
        );
      case 'library':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const LibrarySettingsBody(),
        );
      case 'lyrics':
        children.addAll([
          SwitchListTile(
            title: const Text('Online lyrics'),
            subtitle: const Text(
              'Ask LRCLIB, NetEase and Kugou when no .lrc file exists',
            ),
            value: settings.onlineLyricsEnabled,
            onChanged: (value) =>
                update((s) => s.copyWith(onlineLyricsEnabled: value)),
          ),
          ListTile(
            enabled: settings.onlineLyricsEnabled,
            title: const Text('Lyrics providers'),
            subtitle: Text(
              formatLyricsProvidersSummary(settings.lyricsProviders),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: settings.onlineLyricsEnabled
                ? () => showLyricsProviderPicker(context, ref)
                : null,
          ),
          ListTile(
            title: const Text('Lyrics text size'),
            subtitle: Text('${(settings.lyricsFontScale * 100).round()}%'),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: settings.lyricsFontScale.clamp(0.7, 1.6),
                min: 0.7,
                max: 1.6,
                divisions: 18,
                onChanged: (value) =>
                    update((s) => s.copyWith(lyricsFontScale: value)),
              ),
            ),
          ),
          const _GroupHeader('Lyrics alignment'),
          RadioGroup<String>(
            groupValue: settings.lyricsAlignment,
            onChanged: (value) {
              if (value != null) {
                update((s) => s.copyWith(lyricsAlignment: value));
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final alignment in ['left', 'center'])
                  RadioListTile<String>(
                    value: alignment,
                    title: Text(alignment == 'left' ? 'Left aligned' : 'Centred'),
                  ),
              ],
            ),
          ),
        ]);
      case 'tags':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const ImagesSettingsBody(),
        );
      case 'backup':
        return Scaffold(
          appBar: AppBar(scrolledUnderElevation: 0),
          body: const BackupSettingsBody(),
        );
      case 'about':
        children.addAll([
          const _GroupHeader('Sayuri'),
          ListTile(
            leading: const Icon(Icons.music_note_rounded),
            title: Text('Version ${ref.watch(appVersionProvider).valueOrNull ?? appVersionFallback}'),
            subtitle: const Text('Clean-room, open-source music player'),
            onTap: () => context.push('/about'),
          ),
          ListTile(
            leading: const Icon(Icons.new_releases_outlined),
            title: const Text("What's new"),
            subtitle: const Text('Release notes for this and earlier builds'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/changelog'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Licences'),
            subtitle: const Text('Third-party package licences'),
            onTap: () => showLicensePage(context: context),
          ),
          const _GroupHeader('Diagnostics'),
          SwitchListTile(
            secondary: const Icon(Icons.bug_report_outlined),
            title: const Text('Crash reports'),
            subtitle: const Text(
              'Keep a diagnostic report when the app crashes and show it on '
              'the next launch',
            ),
            value: settings.crashReporting,
            onChanged: (value) =>
                update((s) => s.copyWith(crashReporting: value)),
          ),
        ]);
    }

    if (section == 'appearance') {
      return Scaffold(
        appBar: AppBar(scrolledUnderElevation: 0),
        body: const ThemesColorsBody(),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(_titleFor(section))),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: children,
      ),
    );
  }

  static String _titleFor(String section) => switch (section) {
        'appearance' => 'Themes & Colors',
        'now-playing' => 'Now playing',
        'customization' => 'Customization',
        'playlists' => 'Playlists',
        'playback' => 'Audio',
        'library' => 'Library',
        'lyrics' => 'Lyrics',
        'tags' => 'Images',
        'backup' => 'Backup & restore',
        'about' => 'About',
        _ => 'Settings',
      };

}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 6),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}

Future<String?> pickFolderDialog(
  BuildContext context, {
  required String title,
  Future<List<String>> Function()? rootsLoader,
}) async {
  final roots = await (rootsLoader ?? candidateScanFolders)();
  if (!context.mounted) return null;
  return showDialog<String>(
    context: context,
    builder: (_) => _FolderPickerDialog(title: title, initialRoots: roots),
  );
}

class _FolderPickerDialog extends StatefulWidget {
  const _FolderPickerDialog({
    required this.title,
    required this.initialRoots,
  });

  final String title;
  final List<String> initialRoots;

  @override
  State<_FolderPickerDialog> createState() => _FolderPickerDialogState();
}

class _FolderPickerDialogState extends State<_FolderPickerDialog> {
  String? _current;
  List<String> _subdirs = const [];
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialRoots.length == 1) {
      _open(widget.initialRoots.first);
    }
  }

  void _open(String path) {
    final normalized = p.normalize(path);
    try {
      final dir = Directory(normalized);
      final children = dir
          .listSync(recursive: false, followLinks: false)
          .whereType<Directory>()
          .map((d) => p.normalize(d.path))
          .where((d) => !p.basename(d).startsWith('.'))
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      setState(() {
        _current = normalized;
        _subdirs = children;
        _error = null;
      });
    } on FileSystemException {
      setState(() {
        _current = normalized;
        _subdirs = const [];
        _error = 'Permission denied or folder unavailable. Use System picker on Android.';
      });
    } catch (error) {
      setState(() {
        _current = normalized;
        _subdirs = const [];
        _error = '$error';
      });
    }
  }

  Future<void> _openSystemPicker() async {
    String? picked;
    if (Platform.isAndroid) {
      try {
        picked = await const MethodChannel('com.sayuri/playback')
            .invokeMethod<String>('pickDirectoryTree');
      } catch (_) {
        // Fall through to FilePicker if channel is unavailable (e.g. tests).
      }
    }
    if (picked == null || picked.isEmpty) {
      try {
        final uri = await FilePicker.pickDirectory(dialogTitle: widget.title);
        if (uri != null) {
          picked = uri.scheme == 'file' ? uri.toFilePath() : uri.toString();
        }
      } catch (_) {
        picked = null;
      }
    }
    if (picked != null && picked.isNotEmpty && mounted) {
      Navigator.pop(context, p.normalize(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _current;
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        height: 360,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (current != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Up',
                      onPressed: () {
                        final parent = p.dirname(current);
                        if (parent == current) {
                          setState(() {
                            _current = null;
                            _error = null;
                          });
                        } else {
                          _open(parent);
                        }
                      },
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                    Expanded(
                      child: Text(
                        current,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            Expanded(
              child: current == null
                  ? ListView(
                      children: [
                        if (widget.initialRoots.isEmpty)
                          const ListTile(
                            title: Text('No storage roots found'),
                          ),
                        for (final root in widget.initialRoots)
                          ListTile(
                            leading: const Icon(Icons.storage_rounded),
                            title: Text(root),
                            onTap: () => _open(root),
                          ),
                      ],
                    )
                  : ListView(
                      children: [
                        if (_subdirs.isEmpty && _error == null)
                          const ListTile(
                            title: Text('No subfolders'),
                          ),
                        for (final sub in _subdirs)
                          ListTile(
                            leading: const Icon(Icons.folder_rounded),
                            title: Text(p.basename(sub)),
                            onTap: () => _open(sub),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton.icon(
          onPressed: _openSystemPicker,
          icon: const Icon(Icons.folder_open_rounded, size: 18),
          label: const Text('System picker'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: current == null ? null : () => Navigator.pop(context, current),
          child: const Text('Select this folder'),
        ),
      ],
    );
  }
}



