import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../cast/presentation/cast_button.dart';
import '../../library/data/library_providers.dart';
import '../../lyrics/data/lyrics_providers.dart';
import '../../lyrics/presentation/karaoke_line.dart';
import '../data/player_controller.dart';
import '../data/queue.dart';
import '../data/sleep_timer.dart';
import 'queue_sheet.dart';

/// The visual themes available for the now-playing screen.
const List<(String, String)> nowPlayingThemes = [
  ('default', 'Default'),
  ('colored', 'Coloured'),
  ('gradient', 'Gradient'),
  ('blur', 'Blur'),
  ('gradientBlur', 'Gradient blur'),
  ('glow', 'Glow'),
  ('materialYou', 'Material You'),
  ('materialYou2', 'Material You 2'),
  ('shimmer', 'Shimmer'),
  ('editorial', 'Editorial'),
  ('editorialBlur', 'Editorial blur'),
];

String themeLabel(String id) {
  for (final theme in nowPlayingThemes) {
    if (theme.$1 == id) return theme.$2;
  }
  return 'Default';
}

/// The expanded full-screen now-playing sheet.
class PlayerSheet extends ConsumerStatefulWidget {
  const PlayerSheet({super.key, this.onCollapse});

  final VoidCallback? onCollapse;

  @override
  ConsumerState<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends ConsumerState<PlayerSheet> {
  bool _showLyrics = false;
  PageController? _artPageController;
  int _lastSyncedQueueIndex = -1;
  bool _syncingFromQueue = false;

  void _ensureArtController(int currentIndex) {
    if (_artPageController == null) {
      _lastSyncedQueueIndex = currentIndex;
      _artPageController = PageController(initialPage: currentIndex);
      return;
    }
    if (_lastSyncedQueueIndex != currentIndex &&
        _artPageController!.hasClients) {
      _lastSyncedQueueIndex = currentIndex;
      _syncingFromQueue = true;
      _artPageController!
          .animateToPage(
            currentIndex,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() => _syncingFromQueue = false);
    }
  }

  @override
  void dispose() {
    _artPageController?.dispose();
    super.dispose();
  }

  void _collapseAndPush(String route) {
    final router = GoRouter.of(context);
    if (widget.onCollapse != null) {
      widget.onCollapse!();
    } else {
      Navigator.maybePop(context);
    }
    router.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final song = state.current;
    final scheme = Theme.of(context).colorScheme;
    final theme = settings.nowPlayingTheme;
    final editorial = theme.startsWith('editorial');

    if (song == null) {
      return const SizedBox.shrink();
    }

    final queueSongs = state.queue.songs;
    final queueIndex =
        state.queue.index.clamp(0, (queueSongs.length - 1).clamp(0, 999999));
    _ensureArtController(queueIndex);
    final favoriteSongs = ref.watch(favoritesProvider).valueOrNull;
    final isFavorite = favoriteSongs != null
        ? favoriteSongs.any((s) => s.id == song.id)
        : song.isFavorite;

    return NowPlayingBackground(
      theme: theme,
      artworkPath: song.artworkPath,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 2),
              child: GestureDetector(
                onTap: widget.onCollapse ?? () => Navigator.maybePop(context),
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            _TopBar(
              song: song,
              source: state.source.label,
              onCollapse: widget.onCollapse,
            ),
            Expanded(
              child: Stack(
                children: [
                  SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
                    child: Column(
                      children: [
                        _ArtworkPager(
                          songs: queueSongs.isEmpty ? [song] : queueSongs,
                          currentIndex: queueIndex,
                          playing: state.playing,
                          editorial: editorial,
                          artworkRadius: editorial
                              ? 6.0
                              : (theme == 'materialYou2' ? 28.0 : 18.0),
                          controller: _artPageController!,
                          onPageChanged: (page) {
                            if (_syncingFromQueue) return;
                            if (page != state.queue.index) {
                              _lastSyncedQueueIndex = page;
                              controller.jumpToIndex(page);
                            }
                          },
                        ),
                        const SizedBox(height: 16),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _collapseAndPush(
                            '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                            '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              song.title,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: (editorial
                                      ? Theme.of(context).textTheme.displaySmall
                                      : Theme.of(context).textTheme.headlineSmall)
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => _collapseAndPush(
                            '/artist?name=${Uri.encodeQueryComponent(song.displayArtist)}',
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            child: Text(
                              song.displayArtist,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                  ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        _Progress(
                          state: state,
                          song: song,
                          onSeek: controller.seek,
                        ),
                        const SizedBox(height: 8),
                        _Controls(state: state, controller: controller),
                        const SizedBox(height: 6),
                        _VolumeSlider(
                          volume: state.volume,
                          onChanged: controller.setVolume,
                        ),
                      ],
                    ),
                  ),
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    left: 0,
                    right: 0,
                    bottom: _showLyrics ? 0 : -MediaQuery.sizeOf(context).height,
                    height: MediaQuery.sizeOf(context).height * 0.62,
                    child: LyricsPanel(
                      song: song,
                      position: state.position,
                      onSeek: controller.seek,
                      onClose: () => setState(() => _showLyrics = false),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _BottomAction(
                    icon: Icons.lyrics_rounded,
                    label: 'Lyrics',
                    active: _showLyrics,
                    onTap: () => setState(() => _showLyrics = !_showLyrics),
                  ),
                  _BottomAction(
                    icon: isFavorite
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    label: 'Favorite',
                    active: isFavorite,
                    activeColor: const Color(0xFFE5534B),
                    onTap: () => ref
                        .read(libraryActionsProvider)
                        .toggleFavorite(
                          song.copyWith(isFavorite: isFavorite),
                        ),
                  ),
                  _BottomAction(
                    icon: Icons.bedtime_rounded,
                    label: state.sleepRemaining != null
                        ? formatDuration(state.sleepRemaining!)
                        : (state.sleepFinishesTrack ? 'End' : 'Sleep'),
                    active: state.sleepRemaining != null ||
                        state.sleepFinishesTrack,
                    onTap: () => showSleepTimerSheet(context),
                  ),
                  _BottomAction(
                    icon: Icons.format_list_bulleted_rounded,
                    label: 'Queue',
                    onTap: () => showQueueSheet(context),
                  ),
                  _BottomAction(
                    icon: Icons.more_horiz_rounded,
                    label: 'More',
                    onTap: () => _showMoreSheet(context, song),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showMoreSheet(BuildContext context, Song song) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.album_rounded),
              title: const Text('Go to album'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush(
                  '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                  '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_rounded),
              title: const Text('Go to artist'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush(
                  '/artist?name=${Uri.encodeQueryComponent(song.displayArtist)}',
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.equalizer_rounded),
              title: const Text('Equalizer'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush('/equalizer');
              },
            ),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: const Text('Edit lyrics'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush('/lyrics-editor?song=${song.id}');
              },
            ),
            ListTile(
              leading: const Icon(Icons.sell_outlined),
              title: const Text('Edit tags'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush('/tag-editor?song=${song.id}');
              },
            ),
            ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: const Text('Now playing theme'),
              onTap: () {
                Navigator.pop(sheetCtx);
                _collapseAndPush('/theme-editor');
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends ConsumerWidget {
  const _TopBar({
    required this.song,
    required this.source,
    this.onCollapse,
  });

  final Song song;
  final String source;
  final VoidCallback? onCollapse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(playerControllerProvider.notifier);
    final settings = ref.read(settingsProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Collapse',
            onPressed: onCollapse ?? () => Navigator.maybePop(context),
            icon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
          Expanded(
            child: Column(
              children: [
                Text(
                  source.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w600,
                      ),
                ),
                Text(
                  themeLabel(settings.nowPlayingTheme),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                ),
              ],
            ),
          ),
          const CastButton(),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (value) async {
              switch (value) {
                case 'album':
                  final router = GoRouter.of(context);
                  if (onCollapse != null) {
                    onCollapse!();
                  } else {
                    Navigator.pop(context);
                  }
                  router.push(
                    '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                    '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
                  );
                case 'repeat':
                  final next = switch (ref.read(playerControllerProvider).repeat) {
                    RepeatMode.off => RepeatMode.all,
                    RepeatMode.all => RepeatMode.one,
                    RepeatMode.one => RepeatMode.off,
                  };
                  controller.setRepeat(next);
                case 'shuffle':
                  controller.setShuffle(
                    ref.read(playerControllerProvider).shuffle == ShuffleMode.off
                        ? ShuffleMode.songs
                        : ShuffleMode.off,
                  );
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'album', child: Text('Go to album')),
              PopupMenuItem(value: 'repeat', child: Text('Cycle repeat mode')),
              PopupMenuItem(value: 'shuffle', child: Text('Toggle shuffle')),
            ],
          ),
        ],
      ),
    );
  }
}

class _ArtworkPager extends StatelessWidget {
  const _ArtworkPager({
    required this.songs,
    required this.currentIndex,
    required this.playing,
    required this.editorial,
    required this.artworkRadius,
    required this.controller,
    required this.onPageChanged,
  });

  final List<Song> songs;
  final int currentIndex;
  final bool playing;
  final bool editorial;
  final double artworkRadius;
  final PageController controller;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final baseDim = (size.width - 56).clamp(160.0, 360.0);
    final dimension = editorial ? baseDim * 0.86 : baseDim;

    return SizedBox(
      height: dimension,
      child: PageView.builder(
        controller: controller,
        itemCount: songs.length,
        onPageChanged: onPageChanged,
        itemBuilder: (context, index) {
          final item = songs[index];
          final active = index == currentIndex;
          return Center(
            child: AnimatedScale(
              scale: (active && playing) ? 1.0 : 0.93,
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: SizedBox(
                width: dimension,
                height: dimension,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(artworkRadius),
                  child: AlbumArtwork(
                    path: item.artworkPath,
                    label: item.displayAlbum,
                    size: dimension,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _VolumeSlider extends StatelessWidget {
  const _VolumeSlider({required this.volume, required this.onChanged});

  final double volume;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(
            volume <= 0.01
                ? Icons.volume_off_rounded
                : Icons.volume_down_rounded,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 2.5,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
              ),
              child: Slider(
                value: volume.clamp(0.0, 1.0),
                onChanged: onChanged,
              ),
            ),
          ),
          Icon(
            Icons.volume_up_rounded,
            size: 18,
            color: scheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _Progress extends StatefulWidget {
  const _Progress({
    required this.state,
    required this.song,
    required this.onSeek,
  });

  final PlayerState state;
  final Song song;
  final Future<void> Function(Duration) onSeek;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  double? _dragValue;

  String _audioTelemetry(Song song) {
    final parts = <String>[];
    final fmt = (song.format ?? '').trim();
    if (fmt.isNotEmpty) {
      parts.add(fmt.toUpperCase());
    } else {
      final ext = song.path.split('.').last.trim();
      if (ext.isNotEmpty && ext.length <= 6) parts.add(ext.toUpperCase());
    }
    if (song.bitrate != null && song.bitrate! > 0) {
      final kbps = song.bitrate! > 1000 ? song.bitrate! ~/ 1000 : song.bitrate!;
      parts.add('$kbps kbps');
    }
    if (song.sampleRate != null && song.sampleRate! > 0) {
      final khz = (song.sampleRate! / 1000).toStringAsFixed(1);
      parts.add('$khz kHz');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final duration = widget.state.duration;
    final total = duration.inMilliseconds.toDouble();
    final current = widget.state.position.inMilliseconds.toDouble();
    final value = _dragValue ?? current.clamp(0, total <= 0 ? 1 : total).toDouble();
    final shown = Duration(milliseconds: value.round());
    final telemetry = _audioTelemetry(widget.song);
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Slider(
          value: value,
          max: total <= 0 ? 1 : total,
          onChanged: (next) => setState(() => _dragValue = next),
          onChangeEnd: (next) {
            widget.onSeek(Duration(milliseconds: next.round()));
            setState(() => _dragValue = null);
          },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatDuration(shown), style: Theme.of(context).textTheme.labelSmall),
              if (telemetry.isNotEmpty)
                Text(
                  telemetry,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
              Text(formatDuration(duration), style: Theme.of(context).textTheme.labelSmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.controller});

  final PlayerState state;
  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          tooltip: 'Shuffle',
          isSelected: state.shuffle != ShuffleMode.off,
          onPressed: () => controller.setShuffle(
            state.shuffle == ShuffleMode.off ? ShuffleMode.songs : ShuffleMode.off,
          ),
          icon: const Icon(Icons.shuffle_rounded),
          color: state.shuffle != ShuffleMode.off ? scheme.primary : null,
        ),
        IconButton(
          tooltip: 'Previous',
          iconSize: 38,
          onPressed: controller.skipToPrevious,
          icon: const Icon(Icons.skip_previous_rounded),
        ),
        FilledButton(
          onPressed: controller.toggle,
          style: FilledButton.styleFrom(
            shape: const CircleBorder(),
            padding: const EdgeInsets.all(18),
          ),
          child: state.buffering
              ? const SizedBox(
                  width: 26,
                  height: 26,
                  child: CircularProgressIndicator(strokeWidth: 2.4),
                )
              : Icon(
                  state.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  size: 32,
                ),
        ),
        IconButton(
          tooltip: 'Next',
          iconSize: 38,
          onPressed: controller.skipToNext,
          icon: const Icon(Icons.skip_next_rounded),
        ),
        IconButton(
          tooltip: 'Repeat',
          isSelected: state.repeat != RepeatMode.off,
          onPressed: () => controller.setRepeat(
            switch (state.repeat) {
              RepeatMode.off => RepeatMode.all,
              RepeatMode.all => RepeatMode.one,
              RepeatMode.one => RepeatMode.off,
            },
          ),
          icon: Icon(
            state.repeat == RepeatMode.one
                ? Icons.repeat_one_rounded
                : Icons.repeat_rounded,
          ),
          color: state.repeat != RepeatMode.off ? scheme.primary : null,
        ),
      ],
    );
  }
}

class _BottomAction extends StatelessWidget {
  const _BottomAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.active = false,
    this.activeColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final Color? activeColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active ? (activeColor ?? scheme.primary) : scheme.onSurfaceVariant;
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}

final _artworkColorsProvider =
    FutureProvider.family<(Color, Color)?, String?>((ref, path) async {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final scheme = await ColorScheme.fromImageProvider(
      provider: FileImage(file),
      brightness: Brightness.dark,
    );
    return (scheme.primary, scheme.secondary);
  } catch (_) {
    return null;
  }
});

/// Builds the themed backdrop behind the player sheet.
class NowPlayingBackground extends ConsumerWidget {
  const NowPlayingBackground({
    super.key,
    required this.theme,
    required this.artworkPath,
    required this.child,
  });

  final String theme;
  final String? artworkPath;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final file = artworkPath == null ? null : File(artworkPath!);
    final hasArt = file != null && file.existsSync();
    final extracted = ref.watch(_artworkColorsProvider(artworkPath)).valueOrNull;
    final dominant = extracted?.$1 ?? scheme.primaryContainer;
    final secondary = extracted?.$2 ?? scheme.secondaryContainer;
    final isDarkTheme = theme == 'blur' ||
        theme == 'editorialBlur' ||
        theme == 'gradient' ||
        theme == 'gradientBlur';

    Widget artwork({double blur = 0}) {
      if (!hasArt) return const SizedBox.shrink();
      final image = Image.file(
        file,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      );
      return blur <= 0
          ? image
          : ImageFiltered(
              imageFilter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: image,
            );
    }

    Widget backdrop;
    switch (theme) {
      case 'colored':
        backdrop = ColoredBox(color: scheme.primaryContainer);
      case 'gradient':
        backdrop = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                dominant.withValues(alpha: 0.92),
                Color.lerp(secondary, Colors.black, 0.58)!,
                const Color(0xFF0E0E12),
              ],
            ),
          ),
        );
      case 'blur':
      case 'editorialBlur':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: scheme.surface),
            artwork(blur: 48),
            ColoredBox(
              color: Colors.black.withValues(
                alpha: theme == 'editorialBlur' ? 0.62 : 0.50,
              ),
            ),
          ],
        );
      case 'gradientBlur':
        backdrop = Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: scheme.surface),
            artwork(blur: 36),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    dominant.withValues(alpha: 0.55),
                    Colors.black.withValues(alpha: 0.80),
                  ],
                ),
              ),
            ),
          ],
        );
      case 'glow':
        backdrop = DecoratedBox(
          decoration: BoxDecoration(
            color: scheme.surface,
            gradient: RadialGradient(
              center: const Alignment(0, -0.5),
              radius: 1.1,
              colors: [
                scheme.primaryContainer.withValues(alpha: 0.85),
                scheme.surface,
              ],
            ),
          ),
        );
      case 'materialYou':
      case 'materialYou2':
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final amount = isDark ? (theme == 'materialYou2' ? 0.28 : 0.16) : 0.10;
        final tinted = Color.lerp(scheme.surface, dominant, amount)!;
        backdrop = ColoredBox(color: tinted);
      case 'shimmer':
        backdrop = _ShimmerBackdrop(scheme: scheme, child: const SizedBox.expand());
      case 'editorial':
      default:
        backdrop = ColoredBox(color: scheme.surface);
    }

    final content = isDarkTheme
        ? Theme(
            data: Theme.of(context).copyWith(
              brightness: Brightness.dark,
              colorScheme: Theme.of(context).colorScheme.copyWith(
                    brightness: Brightness.dark,
                    primary: Color.lerp(secondary, Colors.white, 0.35),
                    onSurface: Colors.white,
                    onSurfaceVariant: Colors.white70,
                  ),
            ),
            child: child,
          )
        : child;

    return Material(
      color: scheme.surface,
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            child: SizedBox.expand(
              key: ValueKey('$theme|${artworkPath ?? ""}'),
              child: backdrop,
            ),
          ),
          content,
        ],
      ),
    );
  }
}

class _ShimmerBackdrop extends StatefulWidget {
  const _ShimmerBackdrop({required this.scheme, required this.child});

  final ColorScheme scheme;
  final Widget child;

  @override
  State<_ShimmerBackdrop> createState() => _ShimmerBackdropState();
}

class _ShimmerBackdropState extends State<_ShimmerBackdrop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = widget.scheme;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Container(
          decoration: BoxDecoration(
            color: scheme.surface,
            gradient: LinearGradient(
              begin: Alignment(-1 + t * 2, -1),
              end: Alignment(1 + t * 2, 1),
              colors: [
                scheme.surface,
                scheme.primaryContainer.withValues(alpha: 0.7),
                scheme.surface,
              ],
            ),
          ),
          child: child,
        );
      },
      child: widget.child,
    );
  }
}

/// The synced lyrics panel with auto-scroll and tap-to-seek.
class LyricsPanel extends ConsumerStatefulWidget {
  const LyricsPanel({
    super.key,
    required this.song,
    required this.position,
    required this.onSeek,
    this.onClose,
  });

  final Song song;
  final Duration position;
  final Future<void> Function(Duration) onSeek;
  final VoidCallback? onClose;

  @override
  ConsumerState<LyricsPanel> createState() => _LyricsPanelState();
}

class _LyricsPanelState extends ConsumerState<LyricsPanel> {
  final ScrollController _scroll = ScrollController();
  int _lastIndex = -1;
  bool _userScrolling = false;

  @override
  void didUpdateWidget(covariant LyricsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final lyrics = ref.read(songLyricsProvider(widget.song.id)).valueOrNull;
    if (lyrics == null || !lyrics.lyrics.isSynced) return;
    final index = lyrics.lyrics.activeIndex(widget.position);
    if (index != _lastIndex) {
      _lastIndex = index;
      if (!_userScrolling) _scrollTo(index);
    }
  }

  void _scrollTo(int index) {
    if (!_scroll.hasClients || index < 0) return;
    final height = MediaQuery.sizeOf(context).height * 0.62;
    final target = (index * 52.0) - height / 2 + 60;
    _scroll.animateTo(
      target.clamp(0, _scroll.position.maxScrollExtent),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(songLyricsProvider(widget.song.id));
    final scheme = Theme.of(context).colorScheme;
    final settings = ref.watch(settingsProvider);
    final scale = settings.lyricsFontScale;

    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: 20),
              Expanded(
                child: Text(
                  'Lyrics',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (async.valueOrNull != null)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(async.valueOrNull!.provider),
                  ),
                ),
              IconButton(
                tooltip: 'Search with custom title/artist',
                onPressed: () => _showQueryOverrideDialog(context, widget.song),
                icon: const Icon(Icons.search_rounded),
              ),
              IconButton(
                tooltip: 'Edit lyrics',
                onPressed: () => context.push('/lyrics-editor?song=${widget.song.id}'),
                icon: const Icon(Icons.edit_rounded),
              ),
              IconButton(
                tooltip: 'Close lyrics',
                onPressed: widget.onClose,
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
          Expanded(
            child: async.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => EmptyState(
                icon: Icons.lyrics_outlined,
                title: 'Lyrics unavailable',
                message: '$error',
              ),
              data: (result) {
                if (result.lyrics.isEmpty) {
                  return EmptyState(
                    icon: Icons.lyrics_outlined,
                    title: 'No lyrics yet',
                    message: result.error ??
                        'Add a .lrc file next to the track, write your own, or '
                            'let Sayuri search online.',
                  );
                }
                if (!result.lyrics.isSynced) {
                  return SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Text(
                      result.lyrics.plain,
                      textAlign: settings.lyricsAlignment == 'left'
                          ? TextAlign.left
                          : TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .bodyLarge
                          ?.copyWith(height: 1.6, fontSize: 17 * scale),
                    ),
                  );
                }
                final lines = result.lyrics.lines;
                final active = result.lyrics.activeIndex(widget.position);
                return NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    if (notification is UserScrollNotification) {
                      _userScrolling = notification.direction !=
                          ScrollDirection.idle;
                    }
                    return false;
                  },
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.symmetric(vertical: 120),
                    itemCount: lines.length,
                    itemBuilder: (context, index) {
                      final line = lines[index];
                      final isActive = index == active;
                      return InkWell(
                        onTap: () => widget.onSeek(line.time),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 240),
                          curve: Curves.easeOut,
                          padding: EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: isActive ? 14 : 11,
                          ),
                          child: AnimatedDefaultTextStyle(
                            duration: const Duration(milliseconds: 240),
                            style: (Theme.of(context).textTheme.titleMedium ??
                                    const TextStyle())
                                .copyWith(
                              fontSize: 19 * scale,
                              height: 1.35,
                              fontWeight:
                                  isActive ? FontWeight.w700 : FontWeight.w500,
                              color: isActive
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant.withValues(
                                      alpha: 0.72,
                                    ),
                            ),
                            child: line.hasWords
                                ? KaraokeLine(
                                    line: line,
                                    position: widget.position,
                                    nextLineTime: index + 1 < lines.length
                                        ? lines[index + 1].time
                                        : null,
                                    textAlign: settings.lyricsAlignment == 'left'
                                        ? TextAlign.left
                                        : TextAlign.center,
                                  )
                                : Text(
                                    line.text.isEmpty ? '♪' : line.text,
                                    textAlign: settings.lyricsAlignment == 'left'
                                        ? TextAlign.left
                                        : TextAlign.center,
                                  ),
                          ),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showQueryOverrideDialog(BuildContext context, Song song) async {
    final current = ref.read(lyricsQueryOverrideProvider(song.id));
    final titleCtrl = TextEditingController(text: current.title ?? song.title);
    final artistCtrl = TextEditingController(
      text: current.artist ?? (song.artist ?? ''),
    );
    final result = await showDialog<LyricsSearchQuery>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Search lyrics'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: artistCtrl,
              decoration: const InputDecoration(labelText: 'Artist'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              LyricsSearchQuery(
                title: titleCtrl.text.trim(),
                artist: artistCtrl.text.trim(),
              ),
            ),
            child: const Text('Search'),
          ),
        ],
      ),
    );
    titleCtrl.dispose();
    artistCtrl.dispose();
    if (result == null) return;
    ref.read(lyricsQueryOverrideProvider(song.id).notifier).state = result;
    ref.invalidate(songLyricsProvider(song.id));
  }
}

/// Opens the sleep-timer dial sheet.
Future<void> showSleepTimerSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => const SleepTimerSheet(),
    );

class SleepTimerSheet extends ConsumerStatefulWidget {
  const SleepTimerSheet({super.key});

  @override
  ConsumerState<SleepTimerSheet> createState() => _SleepTimerSheetState();
}

class _SleepTimerSheetState extends ConsumerState<SleepTimerSheet> {
  Duration _selected = const Duration(minutes: 30);
  bool _finishTrack = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final running = state.sleepRemaining;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sleep timer', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              running == null
                  ? 'Stop playback after a set time'
                  : '${formatCountdown(running)} remaining',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final preset in sleepTimerPresets)
                  ChoiceChip(
                    label: Text('${preset.inMinutes} min'),
                    selected: _selected == preset,
                    onSelected: (_) => setState(() => _selected = preset),
                    showCheckmark: false,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _finishTrack,
              onChanged: (value) => setState(() => _finishTrack = value),
              title: const Text('Finish the current track'),
              subtitle: const Text(
                'Let the last song play out instead of fading mid-track',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (running != null)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () {
                        controller.cancelSleepTimer();
                        Navigator.pop(context);
                      },
                      child: const Text('Cancel timer'),
                    ),
                  ),
                if (running != null) const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      controller.startSleepTimer(
                        _selected,
                        finishCurrentTrack: _finishTrack,
                      );
                      Navigator.pop(context);
                    },
                    child: const Text('Start'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Dialogs entry point used by the shell's sleep action.
Future<void> openSleepTimer(BuildContext context) => showSleepTimerSheet(context);

/// Convenience used by the home screen for "shuffle favourites".
Future<void> shuffleFavorites(BuildContext context, WidgetRef ref) async {
  final favourites = await ref.read(favoritesProvider.future);
  if (favourites.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No favourites yet')),
      );
    }
    return;
  }
  await ref.read(playerControllerProvider.notifier).playQueue(
        favourites..shuffle(),
        source: PlaybackSource.favorites,
        shuffle: ShuffleMode.songs,
      );
}

/// ReplayGain state label used by the settings screen.
String replayGainLabel(ReplayGainMode mode) => switch (mode) {
      ReplayGainMode.off => 'Off',
      ReplayGainMode.track => 'Track',
      ReplayGainMode.album => 'Album',
    };
