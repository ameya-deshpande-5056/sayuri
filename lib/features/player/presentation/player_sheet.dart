import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/router/app_router.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../cast/presentation/cast_button.dart';
import '../../library/data/library_providers.dart';
import '../../lyrics/data/lyrics_providers.dart';
import '../../lyrics/presentation/karaoke_line.dart';
import '../../shell/presentation/selection.dart';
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
    final router = GoRouter.maybeOf(context) ?? appRouter;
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
        child: Column(
          children: [
            // Subtle drag handle at top (tap to collapse).
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onCollapse ?? () => Navigator.maybePop(context),
              child: Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            // Swipeable album art PageView or inline synced lyrics.
            Expanded(
              flex: 5,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                child: _showLyrics
                    ? Padding(
                        key: ValueKey('lyrics_${song.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 4,
                        ),
                        child: LyricsPanel(
                          song: song,
                          position: state.position,
                          onSeek: controller.seek,
                          onClose: () => setState(() => _showLyrics = false),
                        ),
                      )
                    : _ArtworkPager(
                        key: const ValueKey('art_pager'),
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
              ),
            ),
            // Seekbar + timestamps + audio telemetry.
            _Progress(
              state: state,
              song: song,
              onSeek: controller.seek,
            ),
            const SizedBox(height: 10),
            // Song title (taps -> Album) & Artist (taps -> Artist).
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: (editorial
                                ? Theme.of(context).textTheme.headlineMedium
                                : Theme.of(context).textTheme.titleLarge)
                            ?.copyWith(
                          fontSize: editorial ? 24 : 21,
                          fontWeight: FontWeight.w700,
                        ),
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
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            // Primary playback controls: Repeat | Prev | Play/Pause | Next | Shuffle.
            _Controls(state: state, controller: controller),
            const SizedBox(height: 8),
            // Volume slider.
            _VolumeSlider(
              volume: state.volume,
              onChanged: controller.setVolume,
            ),
            // Bottom 5-icon action bar (Lyrics, Favorite, Sleep Timer, Queue, More).
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  IconButton(
                    tooltip: 'Lyrics',
                    onPressed: () => setState(() => _showLyrics = !_showLyrics),
                    icon: Icon(
                      _showLyrics
                          ? Icons.lyrics_rounded
                          : Icons.lyrics_outlined,
                      color:
                          _showLyrics ? scheme.primary : scheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Favorite',
                    onPressed: () => ref
                        .read(libraryActionsProvider)
                        .toggleFavorite(
                          song.copyWith(isFavorite: isFavorite),
                        ),
                    icon: Icon(
                      isFavorite
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: isFavorite
                          ? const Color(0xFFE5534B)
                          : scheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Sleep timer',
                    onPressed: () => showSleepTimerSheet(context),
                    icon: state.sleepRemaining != null
                        ? Text(
                            formatDuration(state.sleepRemaining!),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: scheme.primary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          )
                        : Icon(
                            state.sleepFinishesTrack
                                ? Icons.bedtime_rounded
                                : Icons.bedtime_outlined,
                            color: state.sleepFinishesTrack
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            size: 22,
                          ),
                  ),
                  IconButton(
                    tooltip: 'Queue',
                    onPressed: () => showQueueSheet(context),
                    icon: Icon(
                      Icons.queue_music_rounded,
                      color: scheme.onSurfaceVariant,
                      size: 22,
                    ),
                  ),
                  IconButton(
                    tooltip: 'More',
                    onPressed: () => _showMoreSheet(context, song),
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      color: scheme.onSurfaceVariant,
                      size: 22,
                    ),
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
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.album_outlined),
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
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('Go to artist'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _collapseAndPush(
                    '/artist?name=${Uri.encodeQueryComponent(song.displayArtist)}',
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.lyrics_outlined),
                title: const Text('Full-screen & Edit lyrics'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _collapseAndPush('/lyrics-editor?song=${song.id}');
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
                leading: const CastButton(),
                title: const Text('Cast'),
                onTap: () => Navigator.pop(sheetCtx),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded),
                title: const Text('Add to playlist'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  showDialog<void>(
                    context: context,
                    builder: (_) => AddToPlaylistDialog(songIds: [song.id]),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Tag editor'),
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
      ),
    );
  }
}

class _ArtworkPager extends StatelessWidget {
  const _ArtworkPager({
    super.key,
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
    return PageView.builder(
      controller: controller,
      itemCount: songs.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, index) {
        final item = songs[index];
        final active = index == currentIndex;
        return Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 8),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final baseDim =
                    constraints.biggest.shortestSide.clamp(160.0, 340.0);
                final dimension = editorial ? baseDim * 0.88 : baseDim;
                return AnimatedScale(
                  scale: (active && playing) ? 1.0 : 0.93,
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  child: Container(
                    width: dimension,
                    height: dimension,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(artworkRadius),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.34),
                          blurRadius: 28,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(artworkRadius),
                      child: AlbumArtwork(
                        path: item.artworkPath,
                        label: item.displayAlbum,
                        size: dimension,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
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
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Icon(
            volume <= 0.01
                ? Icons.volume_off_rounded
                : Icons.volume_down_rounded,
            size: 20,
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
            size: 20,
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
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.5,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              inactiveTrackColor: scheme.onSurface.withValues(alpha: 0.2),
            ),
            child: Slider(
              value: value,
              max: total <= 0 ? 1 : total,
              onChanged: (next) => setState(() => _dragValue = next),
              onChangeEnd: (next) {
                widget.onSeek(Duration(milliseconds: next.round()));
                setState(() => _dragValue = null);
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  formatDuration(shown),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                if (telemetry.isNotEmpty)
                  Flexible(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        telemetry,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant
                                  .withValues(alpha: 0.8),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                      ),
                    ),
                  ),
                Text(
                  formatDuration(duration),
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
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

class _Controls extends StatelessWidget {
  const _Controls({required this.state, required this.controller});

  final PlayerState state;
  final PlayerController controller;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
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
              size: 22,
            ),
            color: state.repeat != RepeatMode.off
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
          IconButton(
            tooltip: 'Previous',
            iconSize: 34,
            onPressed: controller.skipToPrevious,
            icon: const Icon(Icons.skip_previous_rounded),
          ),
          SizedBox(
            width: 64,
            height: 64,
            child: FilledButton(
              onPressed: controller.toggle,
              style: FilledButton.styleFrom(
                shape: const CircleBorder(),
                padding: EdgeInsets.zero,
              ),
              child: state.buffering
                  ? SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: scheme.onPrimary,
                      ),
                    )
                  : Icon(
                      state.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 34,
                    ),
            ),
          ),
          IconButton(
            tooltip: 'Next',
            iconSize: 34,
            onPressed: controller.skipToNext,
            icon: const Icon(Icons.skip_next_rounded),
          ),
          IconButton(
            tooltip: 'Shuffle',
            isSelected: state.shuffle != ShuffleMode.off,
            onPressed: () => controller.setShuffle(
              state.shuffle == ShuffleMode.off
                  ? ShuffleMode.songs
                  : ShuffleMode.off,
            ),
            icon: const Icon(Icons.shuffle_rounded, size: 22),
            color: state.shuffle != ShuffleMode.off
                ? scheme.primary
                : scheme.onSurfaceVariant,
          ),
        ],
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          child: Row(
            children: [
              if (async.valueOrNull != null)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(async.valueOrNull!.provider),
                  ),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Search with custom title/artist',
                onPressed: () => _showQueryOverrideDialog(context, widget.song),
                icon: Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              TextButton.icon(
                onPressed: () {
                  widget.onClose?.call();
                  (GoRouter.maybeOf(context) ?? appRouter)
                      .push('/lyrics-editor?song=${widget.song.id}');
                },
                icon: Icon(
                  Icons.open_in_full_rounded,
                  size: 16,
                  color: scheme.primary,
                ),
                label: Text(
                  'Edit / Full',
                  style: TextStyle(fontSize: 12.5, color: scheme.primary),
                ),
              ),
            ],
          ),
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
                return Center(
                  child: Text(
                    result.error ?? 'No lyrics available',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                );
              }
              if (!result.lyrics.isSynced) {
                return Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 16,
                    ),
                    child: Text(
                      result.lyrics.plain,
                      textAlign: settings.lyricsAlignment == 'left'
                          ? TextAlign.left
                          : TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            height: 1.6,
                            fontSize: 18 * scale,
                            color: scheme.onSurface.withValues(alpha: 0.85),
                          ),
                    ),
                  ),
                );
              }
              final lines = result.lyrics.lines;
              final active = result.lyrics.activeIndex(widget.position);
              return NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification is UserScrollNotification) {
                    _userScrolling =
                        notification.direction != ScrollDirection.idle;
                  }
                  return false;
                },
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 28,
                    vertical: 48,
                  ),
                  itemCount: lines.length,
                  itemBuilder: (context, index) {
                    final line = lines[index];
                    final isActive = index == active;
                    return GestureDetector(
                      onTap: () => widget.onSeek(line.time),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 200),
                          style: (Theme.of(context).textTheme.titleMedium ??
                                  const TextStyle())
                              .copyWith(
                            fontSize: (isActive ? 24 : 20) * scale,
                            height: 1.3,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w500,
                            color: isActive
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant
                                    .withValues(alpha: 0.45),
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
      child: SingleChildScrollView(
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
