import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path/path.dart' as p;

import '../../../core/app_version.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../../l10n/l10n.dart';
import '../../library/data/library_providers.dart';
import '../../player/presentation/player_sheet.dart';
import '../../tags/data/artwork_backfill_job.dart';
import 'customization_settings_section.dart';
import 'now_playing_settings_section.dart';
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
        children.addAll([
          const _GroupHeader('Smart playlist durations'),
          ListTile(
            title: const Text('Recently added window'),
            subtitle: Text(settings.recentlyAddedCutoff.label),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final picked = await _pickCutoff(
                context,
                title: 'Recently added window',
                current: settings.recentlyAddedCutoff,
              );
              if (picked != null) {
                update((s) => s.copyWith(recentlyAddedCutoff: picked));
              }
            },
          ),
          ListTile(
            title: const Text('Recently played window'),
            subtitle: Text(settings.recentlyPlayedCutoff.label),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final picked = await _pickCutoff(
                context,
                title: 'Recently played window',
                current: settings.recentlyPlayedCutoff,
              );
              if (picked != null) {
                update((s) => s.copyWith(recentlyPlayedCutoff: picked));
              }
            },
          ),
        ]);
      case 'appearance':
        children.add(const ThemesColorsBody());
      case 'playback':
        children.addAll([
          const _GroupHeader('Engine'),
          RadioGroup<PlaybackEngine>(
            groupValue: settings.engine,
            onChanged: (value) {
              if (value != null) {
                update((s) => s.copyWith(engine: value));
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final engine in PlaybackEngine.values)
                  RadioListTile<PlaybackEngine>(
                    value: engine,
                    enabled: engine != PlaybackEngine.system || _mobile,
                    title: Text(engine == PlaybackEngine.system
                        ? 'System player'
                        : 'Universal (FFmpeg)'),
                    subtitle: Text(_engineDescription(engine)),
                  ),
              ],
            ),
          ),
          const _GroupHeader('Transitions'),
          SwitchListTile(
            title: const Text('Gapless playback'),
            subtitle: const Text('Prepare the next track in advance'),
            value: settings.gapless,
            onChanged: (value) => update((s) => s.copyWith(gapless: value)),
          ),
          ListTile(
            title: const Text('Crossfade'),
            subtitle: Text(
              settings.crossfadeMs == 0
                  ? 'Off'
                  : '${(settings.crossfadeMs / 1000).toStringAsFixed(1)} s',
            ),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: (settings.crossfadeMs / 1000).clamp(0, 12),
                min: 0,
                max: 12,
                divisions: 24,
                onChanged: (value) => update(
                  (s) => s.copyWith(crossfadeMs: (value * 1000).round()),
                ),
              ),
            ),
          ),
          ListTile(
            title: const Text('Pause / resume fade'),
            subtitle: Text(
              settings.fadeDurationMs == 0
                  ? 'Off'
                  : '${(settings.fadeDurationMs / 1000).toStringAsFixed(2)} s',
            ),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: (settings.fadeDurationMs / 1000).clamp(0, 1.0),
                min: 0,
                max: 1.0,
                divisions: 20,
                onChanged: (value) => update(
                  (s) => s.copyWith(fadeDurationMs: (value * 1000).round()),
                ),
              ),
            ),
          ),
          const _GroupHeader('ReplayGain'),
          RadioGroup<ReplayGainMode>(
            groupValue: settings.replayGainMode,
            onChanged: (value) {
              if (value != null) {
                update((s) => s.copyWith(replayGainMode: value));
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final mode in ReplayGainMode.values)
                  RadioListTile<ReplayGainMode>(
                    value: mode,
                    title: Text(replayGainLabel(mode)),
                  ),
              ],
            ),
          ),
          ListTile(
            title: const Text('Preamp'),
            subtitle: Text(
              'Tagged: ${settings.preampDb >= 0 ? '+' : ''}${settings.preampDb.toStringAsFixed(1)} dB · '
              'Untagged: ${settings.replayGainPreampMissingDb >= 0 ? '+' : ''}'
              '${settings.replayGainPreampMissingDb.toStringAsFixed(1)} dB',
            ),
            trailing: const Icon(Icons.tune_rounded),
            onTap: () => _showPreampDialog(context, ref),
          ),
          const _GroupHeader('Speed, pitch and DSP'),
          SwitchListTile(
            title: const Text('Lock pitch to speed'),
            subtitle: const Text(
              'Slowing a track lowers its pitch like a turntable',
            ),
            value: settings.lockPitchToSpeed,
            onChanged: (value) =>
                update((s) => s.copyWith(lockPitchToSpeed: value)),
          ),
          ListTile(
            title: const Text('Volume boost'),
            subtitle: Text(
              settings.volumeBoostDb < 0.05
                  ? 'Off. A look-ahead limiter prevents hard clipping; very '
                      'high values may still distort.'
                  : '+${settings.volumeBoostDb.toStringAsFixed(0)} dB. A '
                      'look-ahead limiter prevents hard clipping; very high '
                      'values may still distort.',
            ),
            trailing: SizedBox(
              width: 170,
              // Oto's slider range is 0–12 dB in 1 dB steps
              // (`audiofx.volume_boost.row` in EqualizerFragment).
              child: Slider(
                value: settings.volumeBoostDb.clamp(0, 12),
                min: 0,
                max: 12,
                divisions: 12,
                onChanged: (value) =>
                    update((s) => s.copyWith(volumeBoostDb: value)),
              ),
            ),
          ),
          ListTile(
            title: const Text('Reverb'),
            subtitle: Text(settings.reverbPreset.label),
            trailing: DropdownButton<ReverbPreset>(
              value: settings.reverbPreset,
              underline: const SizedBox.shrink(),
              items: [
                for (final preset in ReverbPreset.values)
                  DropdownMenuItem(value: preset, child: Text(preset.label)),
              ],
              onChanged: (value) => update(
                (s) => s.copyWith(reverbPreset: value ?? ReverbPreset.off),
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Keep shuffle'),
            subtitle: const Text(
              'Starting a new queue keeps the shuffle mode',
            ),
            value: settings.keepShuffle,
            onChanged: (value) => update((s) => s.copyWith(keepShuffle: value)),
          ),
          SwitchListTile(
            title: const Text('Auto-play on headset connect'),
            subtitle: const Text(
              'Resume when wired headphones or Bluetooth connect',
            ),
            value: settings.autoPlayOnHeadset,
            onChanged: (value) =>
                update((s) => s.copyWith(autoPlayOnHeadset: value)),
          ),
          SwitchListTile(
            title: const Text('Pause on duck'),
            subtitle: const Text(
              'Stop for a notification instead of lowering the volume',
            ),
            value: settings.pauseOnDuck,
            onChanged: (value) => update((s) => s.copyWith(pauseOnDuck: value)),
          ),
          const _GroupHeader('Speed and pitch'),
          ListTile(
            title: const Text('Playback speed'),
            subtitle: Text('${settings.speed.toStringAsFixed(2)}×'),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: settings.speed.clamp(0.5, 2.0),
                min: 0.5,
                max: 2.0,
                divisions: 30,
                onChanged: (value) => update((s) => s.copyWith(speed: value)),
              ),
            ),
          ),
          ListTile(
            title: const Text('Pitch'),
            subtitle: Text('${settings.pitch.toStringAsFixed(2)}×'),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: settings.pitch.clamp(0.5, 2.0),
                min: 0.5,
                max: 2.0,
                divisions: 30,
                onChanged: (value) => update((s) => s.copyWith(pitch: value)),
              ),
            ),
          ),
        ]);
      case 'library':
        final folderRules = ref.watch(folderRulesProvider).valueOrNull ?? const {};
        final dbBlacklistedFolders = {
          for (final entry in folderRules.entries)
            if (entry.value) entry.key,
        };
        final allExcludedFolders = {
          ...settings.excludedFolders,
          ...dbBlacklistedFolders,
        }.toList()
          ..sort();
        final blacklistedSongs =
            (ref.watch(blacklistedSongsProvider).valueOrNull ?? const <String>{})
                .toList()
              ..sort();

        children.addAll([
          const _GroupHeader('Scan folders'),
          if (settings.scanFolders.isEmpty)
            const ListTile(
              leading: Icon(Icons.storage_rounded),
              title: Text('All internal & external storage (default)'),
              subtitle: Text('Scans every accessible folder recursively'),
            ),
          for (final folder in settings.scanFolders)
            ListTile(
              leading: const Icon(Icons.folder_rounded),
              title: Text(folder),
              trailing: IconButton(
                tooltip: 'Remove',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => update(
                  (s) => s.copyWith(
                    scanFolders: s.scanFolders.where((f) => f != folder).toList(),
                  ),
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton.icon(
              onPressed: () async {
                final chosen = await _pickFolder(
                  context,
                  title: 'Add a scan folder',
                );
                if (chosen == null || chosen.isEmpty) return;
                update((s) => s.copyWith(
                      scanFolders: {...s.scanFolders, chosen}.toList(),
                    ));
              },
              icon: const Icon(Icons.create_new_folder_outlined),
              label: const Text('Browse & add folder'),
            ),
          ),
          const _GroupHeader('Tag delimiters'),
          ListTile(
            title: const Text('Artist delimiters'),
            subtitle: Text(settings.delimiters.artists),
            trailing: IconButton(
              icon: const Icon(Icons.edit_rounded),
              onPressed: () async {
                final value = await _promptText(
                  context,
                  title: 'Artist delimiters',
                  initial: settings.delimiters.artists,
                );
                if (value == null) return;
                update((s) => s.copyWith(
                      delimiters: s.delimiters.copyWith(artists: value),
                    ));
              },
            ),
          ),
          ListTile(
            title: const Text('Genre delimiters'),
            subtitle: Text(settings.delimiters.genres),
            trailing: IconButton(
              icon: const Icon(Icons.edit_rounded),
              onPressed: () async {
                final value = await _promptText(
                  context,
                  title: 'Genre delimiters',
                  initial: settings.delimiters.genres,
                );
                if (value == null) return;
                update((s) => s.copyWith(
                      delimiters: s.delimiters.copyWith(genres: value),
                    ));
              },
            ),
          ),
          SwitchListTile(
            title: const Text('Always navigate to first artist'),
            subtitle: const Text(
              'Skip the artist picker when a song credits multiple artists',
            ),
            value: settings.alwaysNavigateToFirstArtist,
            onChanged: (value) =>
                update((s) => s.copyWith(alwaysNavigateToFirstArtist: value)),
          ),
          const _GroupHeader('Excluded / blacklisted folders'),
          if (allExcludedFolders.isEmpty)
            const ListTile(
              leading: Icon(Icons.visibility_off_outlined),
              title: Text('No excluded folders'),
              subtitle: Text('Blacklist any directory to hide it from the library'),
            ),
          for (final folder in allExcludedFolders)
            ListTile(
              leading: const Icon(Icons.visibility_off_rounded),
              title: Text(folder),
              trailing: IconButton(
                tooltip: 'Remove from blacklist',
                icon: const Icon(Icons.close_rounded),
                onPressed: () async {
                  final normFolder = p.normalize(folder);
                  update(
                    (s) => s.copyWith(
                      excludedFolders: s.excludedFolders
                          .where((f) => f != folder && p.normalize(f) != normFolder)
                          .toList(),
                    ),
                  );
                  if (dbBlacklistedFolders.contains(folder) ||
                      dbBlacklistedFolders.contains(normFolder)) {
                    await ref
                        .read(libraryActionsProvider)
                        .setFolderBlacklisted(folder, false);
                  } else {
                    unawaited(
                      ref.read(scanControllerProvider.notifier).scanAll(),
                    );
                  }
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: OutlinedButton.icon(
              onPressed: () async {
                final chosen = await _pickFolder(
                  context,
                  title: 'Blacklist folder',
                );
                if (chosen == null || chosen.isEmpty) return;
                final normalized = p.normalize(chosen);
                update((s) => s.copyWith(
                      excludedFolders: {
                        ...s.excludedFolders.map(p.normalize),
                        normalized,
                      }.toList(),
                    ));
                await ref
                    .read(libraryActionsProvider)
                    .setFolderBlacklisted(normalized, true);
              },
              icon: const Icon(Icons.folder_off_outlined),
              label: const Text('Blacklist folder'),
            ),
          ),
          const _GroupHeader('Blacklisted songs'),
          if (blacklistedSongs.isEmpty)
            const ListTile(
              leading: Icon(Icons.block_rounded),
              title: Text('No blacklisted songs'),
              subtitle: Text('Use a song’s menu to hide it from the library'),
            ),
          for (final songPath in blacklistedSongs)
            ListTile(
              leading: const Icon(Icons.music_off_rounded),
              title: Text(p.basename(songPath)),
              subtitle: Text(
                p.dirname(songPath),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: IconButton(
                tooltip: 'Restore song',
                icon: const Icon(Icons.close_rounded),
                onPressed: () => ref
                    .read(libraryActionsProvider)
                    .setSongBlacklisted(songPath, false),
              ),
            ),
          const _GroupHeader('Filters'),
          ListTile(
            title: const Text('Minimum duration'),
            subtitle: Text(
              settings.minDurationMs == 0
                  ? 'No minimum'
                  : '${(settings.minDurationMs / 1000).round()} s',
            ),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: (settings.minDurationMs / 1000).clamp(0, 120),
                min: 0,
                max: 120,
                divisions: 60,
                onChanged: (value) => update(
                  (s) => s.copyWith(minDurationMs: (value * 1000).round()),
                ),
              ),
            ),
          ),
          ListTile(
            title: const Text('Maximum duration'),
            subtitle: Text(
              settings.maxDurationMs == 0
                  ? 'No maximum'
                  : '${(settings.maxDurationMs / 60000).toStringAsFixed(0)} min',
            ),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: (settings.maxDurationMs / 60000).clamp(0, 120),
                min: 0,
                max: 120,
                divisions: 60,
                onChanged: (value) => update(
                  (s) => s.copyWith(maxDurationMs: (value * 60000).round()),
                ),
              ),
            ),
          ),
          SwitchListTile(
            title: const Text('Include singles'),
            subtitle: const Text(
              'Show one-track albums in the Albums and Album artists lists',
            ),
            value: settings.includeSingles,
            onChanged: (value) =>
                update((s) => s.copyWith(includeSingles: value)),
          ),
          ListTile(
            title: const Text('Recently added window'),
            subtitle: Text(settings.recentlyAddedCutoff.label),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final picked = await _pickCutoff(
                context,
                title: 'Recently added window',
                current: settings.recentlyAddedCutoff,
              );
              if (picked != null) {
                update((s) => s.copyWith(recentlyAddedCutoff: picked));
              }
            },
          ),
          ListTile(
            title: const Text('Recently played window'),
            subtitle: Text(settings.recentlyPlayedCutoff.label),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              final picked = await _pickCutoff(
                context,
                title: 'Recently played window',
                current: settings.recentlyPlayedCutoff,
              );
              if (picked != null) {
                update((s) => s.copyWith(recentlyPlayedCutoff: picked));
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.search_rounded),
            title: const Text('Rescan everything'),
            subtitle: const Text('Re-read tags, durations and artwork'),
            onTap: () => ref.read(scanControllerProvider.notifier).scanAll(),
          ),
        ]);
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
        const providers = [
          ('itunes', 'iTunes Search', 'Free artwork and metadata search'),
          ('deezer', 'Deezer', 'Cover art and album data'),
          ('musicbrainz', 'MusicBrainz', 'Open release and recording database'),
          ('coverart', 'Cover Art Archive', 'Front covers from MusicBrainz IDs'),
          ('wikidata', 'Wikidata', 'Artist descriptions via SPARQL'),
          ('lastfm', 'Last.fm', 'Needs a personal API key'),
        ];
        children.addAll([
          const _GroupHeader('Metadata providers'),
          for (final provider in providers)
            CheckboxListTile(
              value: settings.metadataProviders.contains(provider.$1),
              title: Text(provider.$2),
              subtitle: Text(provider.$3),
              onChanged: (checked) => update((s) {
                final list = [...s.metadataProviders];
                if (checked == true) {
                  if (!list.contains(provider.$1)) list.add(provider.$1);
                } else {
                  list.remove(provider.$1);
                }
                return s.copyWith(metadataProviders: list);
              }),
            ),
          ListTile(
            leading: const Icon(Icons.download_rounded),
            title: const Text('Download metadata and artwork'),
            subtitle: Text(settings.metadataDownloadMode.label),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () async {
              // Oto's MetadataDownloadOptions: Always / Only Wi-Fi / Never.
              final picked = await showDialog<MetadataDownloadMode>(
                context: context,
                builder: (dialogContext) => SimpleDialog(
                  title: const Text('Download metadata and artwork'),
                  children: [
                    for (final mode in MetadataDownloadMode.values)
                      ListTile(
                        title: Text(mode.label),
                        trailing: mode == settings.metadataDownloadMode
                            ? const Icon(Icons.check_rounded)
                            : null,
                        onTap: () => Navigator.pop(dialogContext, mode),
                      ),
                  ],
                ),
              );
              if (picked != null) {
                update((s) => s.copyWith(metadataDownloadMode: picked));
              }
            },
          ),
          SwitchListTile(
            secondary: const Icon(Icons.photo_library_outlined),
            title: const Text('Use MediaStore provided artworks'),
            subtitle: const Text(
              'Faster artwork loading, but it can show the wrong cover',
            ),
            value: settings.useMediaStoreArtwork,
            onChanged: (value) =>
                update((s) => s.copyWith(useMediaStoreArtwork: value)),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('Download missing artwork now'),
            subtitle: const Text('Look up covers for albums that have none'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final filled =
                  await ref.read(artworkBackfillProvider).fillMissingArtwork();
              ref.read(libraryRevisionProvider.notifier).state++;
              messenger.showSnackBar(
                SnackBar(
                  content: Text(
                    filled == 0
                        ? 'No missing artwork could be filled'
                        : 'Filled $filled album cover'
                            '${filled == 1 ? '' : 's'}',
                  ),
                ),
              );
            },
          ),
          ListTile(
            title: const Text('Last.fm API key'),
            subtitle: Text(
              settings.lastfmApiKey.isEmpty ? 'Not set' : 'Saved on this device',
            ),
            trailing: const Icon(Icons.edit_rounded),
            onTap: () async {
              final value = await _promptText(
                context,
                title: 'Last.fm API key',
                initial: settings.lastfmApiKey,
                obscure: true,
              );
              if (value != null) {
                update((s) => s.copyWith(lastfmApiKey: value));
              }
            },
          ),
        ]);
      case 'backup':
        children.addAll([
          const _GroupHeader('Backups'),
          ListTile(
            leading: const Icon(Icons.backup_rounded),
            title: const Text('Open backup and restore'),
            subtitle: const Text('Export or import a versioned JSON backup'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/backup'),
          ),
        ]);
        children.add(
          ListTile(
            title: const Text('Backup interval'),
            trailing: SizedBox(
              width: 150,
              child: DropdownButton<String>(
                isExpanded: true,
                value: settings.backupInterval,
                items: const [
                  DropdownMenuItem(value: 'off', child: Text('Off')),
                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                ],
                onChanged: (value) {
                  if (value != null) {
                    update((s) => s.copyWith(backupInterval: value));
                  }
                },
              ),
            ),
          ),
        );
        if (settings.lastBackupAt != null) {
          children.add(
            ListTile(
              title: const Text('Last backup'),
              subtitle: Text(formatRelativeDate(settings.lastBackupAt)),
            ),
          );
        }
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

  static bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS;

  static String _engineDescription(PlaybackEngine engine) {
    if (engine == PlaybackEngine.system) {
      if (!_mobile) {
        return 'Mobile only. Desktop builds always use the universal engine.';
      }
      return 'Lowest latency and the best battery life. Uses the platform '
          'decoder, so exotic formats depend on the device.';
    }
    return 'The default on every platform: libmpv + FFmpeg decode E-AC-3/'
        'Dolby Digital Plus, ALAC, APE, WavPack, TTA, DSD and every other '
        'container FFmpeg supports, with the equalizer applied live.';
  }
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

/// Picks one of Oto's five `CutOff` values.
Future<LibraryCutOff?> _pickCutoff(
  BuildContext context, {
  required String title,
  required LibraryCutOff current,
}) =>
    showDialog<LibraryCutOff>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: Text(title),
        children: [
          for (final cutoff in LibraryCutOff.values)
            ListTile(
              title: Text(cutoff.label),
              trailing: cutoff == current
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.pop(dialogContext, cutoff),
            ),
        ],
      ),
    );

Future<String?> _promptText(
  BuildContext context, {
  required String title,
  required String initial,
  bool obscure = false,
}) async {
  final controller = TextEditingController(text: initial);
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: controller,
        autofocus: true,
        obscureText: obscure,
        decoration: const InputDecoration(labelText: 'Value'),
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

Future<String?> _pickFolder(
  BuildContext context, {
  required String title,
}) =>
    pickFolderDialog(context, title: title);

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

/// Oto `PreampDialog` (`layout/ba`): dual seekbars for ReplayGain preamp with
/// and without tags, from -15.0 dB to +15.0 dB in 0.2 dB steps.
Future<void> _showPreampDialog(BuildContext context, WidgetRef ref) {
  final initial = ref.read(settingsProvider);
  var tagged = initial.preampDb.clamp(-15.0, 15.0);
  var untagged = initial.replayGainPreampMissingDb.clamp(-15.0, 15.0);
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: const Text('ReplayGain preamp'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'With ReplayGain tags: ${tagged >= 0 ? '+' : ''}${tagged.toStringAsFixed(1)} dB',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Slider(
              value: tagged,
              min: -15.0,
              max: 15.0,
              divisions: 150,
              onChanged: (value) {
                setState(() => tagged = value);
                ref
                    .read(settingsProvider.notifier)
                    .update((s) => s.copyWith(preampDb: value));
              },
            ),
            const SizedBox(height: 8),
            Text(
              'Without ReplayGain tags: ${untagged >= 0 ? '+' : ''}${untagged.toStringAsFixed(1)} dB',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            Slider(
              value: untagged,
              min: -15.0,
              max: 15.0,
              divisions: 150,
              onChanged: (value) {
                setState(() => untagged = value);
                ref.read(settingsProvider.notifier).update(
                      (s) => s.copyWith(replayGainPreampMissingDb: value),
                    );
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                tagged = 0.0;
                untagged = 0.0;
              });
              ref.read(settingsProvider.notifier).update(
                    (s) => s.copyWith(
                      preampDb: 0.0,
                      replayGainPreampMissingDb: 0.0,
                    ),
                  );
            },
            child: const Text('Reset'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Done'),
          ),
        ],
      ),
    ),
  );
}

