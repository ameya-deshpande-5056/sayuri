import 'dart:math' as math;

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
import '../../../core/widgets/delimiter_picker.dart';
import '../../cast/presentation/cast_button.dart';
import '../../library/data/library_providers.dart';
import '../../library/data/song_specs.dart';
import '../../lyrics/data/lyrics_providers.dart';
import '../../lyrics/presentation/karaoke_line.dart';
import '../../shell/presentation/selection.dart';
import '../data/player_controller.dart';
import '../data/queue.dart';
import 'now_playing_themes.dart';
import 'queue_sheet.dart';
import 'sleep_timer_dial.dart';
import 'song_details_sheet.dart';

export 'now_playing_themes.dart'
    show AnimatedPlayPauseIcon, MistBackdrop, NowPlayingBackground;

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
  ('expressive', 'Expressive'),
  ('liquid', 'Liquid'),
  ('mist', 'Mist'),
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
    if (!_artPageController!.hasClients) {
      // While lyrics are shown, PageView is unmounted so hasClients is false.
      // Recreating the controller with initialPage = currentIndex guarantees
      // dismissing lyrics always lands on the active track's artwork instead
      // of snapping back to the stale initialPage.
      if (_lastSyncedQueueIndex != currentIndex ||
          _artPageController!.initialPage != currentIndex) {
        _artPageController!.dispose();
        _artPageController = PageController(initialPage: currentIndex);
        _lastSyncedQueueIndex = currentIndex;
      }
      return;
    }
    if (_lastSyncedQueueIndex != currentIndex) {
      _lastSyncedQueueIndex = currentIndex;
      _syncingFromQueue = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctrl = _artPageController;
        if (!mounted || ctrl == null || !ctrl.hasClients) {
          _syncingFromQueue = false;
          return;
        }
        ctrl
            .animateToPage(
              currentIndex,
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
            )
            .whenComplete(() => _syncingFromQueue = false);
      });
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
    final editorial = theme == 'editorial' || theme == 'editorialBlur';
    final editorialBlur = theme == 'editorialBlur';
    final materialYou = theme == 'materialYou' || theme == 'materialYou2';
    final flatArtwork = theme == 'colored' ||
        theme == 'glow' ||
        materialYou ||
        editorial;
    final artworkRadius = editorial
        ? 22.0
        : (theme == 'materialYou2'
            ? 26.0
            : (theme == 'materialYou' ? 22.0 : 18.0));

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

    void toggleFavorite() => ref
        .read(libraryActionsProvider)
        .toggleFavorite(song.copyWith(isFavorite: isFavorite));

    Widget artOrLyrics() {
      final colors = ref.watch(nowPlayingColorsProvider(song.artworkPath)).valueOrNull;
      return AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        child: _showLyrics
            ? Stack(
                key: ValueKey('lyrics_${song.id}'),
                fit: StackFit.expand,
                children: [
                  if (editorial)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: MistBackdrop(
                        primary: colors?.$1 ?? scheme.primaryContainer,
                        secondary: colors?.$2 ?? scheme.secondaryContainer,
                        baseColor: editorialBlur
                            ? const Color(0xFF0E0F12)
                            : scheme.surface,
                        animate: state.playing,
                      ),
                    ),
                  Padding(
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
                  ),
                ],
              )
            : _ArtworkPager(
                  key: const ValueKey('art_pager'),
                  songs: queueSongs.isEmpty ? [song] : queueSongs,
                  currentIndex: queueIndex,
                  playing: state.playing,
                  editorial: editorial,
                  editorialBlur: editorialBlur,
                  flatArtwork: flatArtwork,
                  artworkRadius: artworkRadius,
                  controller: _artPageController!,
                  onPageChanged: (page) {
                    if (_syncingFromQueue) return;
                    if (page != state.queue.index) {
                      _lastSyncedQueueIndex = page;
                      controller.jumpToIndex(page);
                    }
                  },
                ),
      );
    }

    final viewport = MediaQuery.sizeOf(context);
    final isLandscape = viewport.width > viewport.height && viewport.width >= 560;
    final paneDividerColor = (editorialBlur ||
            theme == 'colored' ||
            theme == 'gradient' ||
            theme == 'blur' ||
            theme == 'gradientBlur' ||
            theme == 'glow' ||
            theme == 'shimmer')
        ? const Color(0x1AFFFFFF)
        : scheme.outlineVariant.withValues(alpha: 0.35);

    final editorialControls = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _collapseAndPush(
                  '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                  '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
                ),
                child: FallingLetterTitle(
                  text: song.title,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.9,
                      ),
                ),
              ),
              const SizedBox(height: 2),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => openArtistPicker(
                  context,
                  ref,
                  song.displayArtist,
                  beforeNavigate: widget.onCollapse ??
                      () => Navigator.maybePop(context),
                ),
                child: MarqueeText(
                  song.displayArtist,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
      _Progress(
        state: state,
        song: song,
        onSeek: controller.seek,
        compactTelemetry: true,
      ),
      const SizedBox(height: 8),
      EditorialTransportRow(
        state: state,
        controller: controller,
        blurVariant: editorialBlur,
      ),
      EditorialToggleRail(
        state: state,
        controller: controller,
        isFavorite: isFavorite,
        onToggleFavorite: toggleFavorite,
        blurVariant: editorialBlur,
      ),
      EditorialChipsRow(
        showLyrics: _showLyrics,
        sleepRemaining: state.sleepRemaining,
        onQueue: () => showQueueSheet(context),
        onLyrics: () => setState(() => _showLyrics = !_showLyrics),
        onSleepTimer: () => showSleepTimerSheet(context),
        onSpeed: () => _showSpeedSheet(context),
        onEqualizer: () => _collapseAndPush('/equalizer'),
        blurVariant: editorialBlur,
      ),
    ];

    final standardControls = <Widget>[
      _Progress(
        state: state,
        song: song,
        onSeek: controller.seek,
        squiggly: materialYou,
      ),
      const SizedBox(height: 10),
      if (materialYou)
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => _collapseAndPush(
                        '/album?name=${Uri.encodeQueryComponent(song.displayAlbum)}'
                        '&artist=${Uri.encodeQueryComponent(song.libraryArtist)}',
                      ),
                      child: MarqueeText(
                        song.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => openArtistPicker(
                        context,
                        ref,
                        song.displayArtist,
                        beforeNavigate: widget.onCollapse ??
                            () => Navigator.maybePop(context),
                      ),
                      child: MarqueeText(
                        song.displayArtist,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontSize: 14,
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Favorite',
                isSelected: isFavorite,
                style: _toggleButtonStyle(
                  scheme,
                  active: isFavorite,
                  activeColor: const Color(0xFFE5534B),
                ),
                onPressed: toggleFavorite,
                icon: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 24,
                ),
              ),
            ],
          ),
        )
      else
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
                  child: MarqueeText(
                    song.title,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ),
              const SizedBox(height: 2),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => openArtistPicker(
                  context,
                  ref,
                  song.displayArtist,
                  beforeNavigate: widget.onCollapse ??
                      () => Navigator.maybePop(context),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  child: MarqueeText(
                    song.displayArtist,
                    textAlign: TextAlign.center,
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
      if (materialYou)
        MaterialYouControls(state: state, controller: controller)
      else
        _Controls(state: state, controller: controller),
      const SizedBox(height: 8),
      if (settings.showVolumeSlider) ...[
        _VolumeSlider(
          volume: state.volume,
          onChanged: controller.setVolume,
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            IconButton(
              tooltip: 'Lyrics',
              isSelected: _showLyrics,
              style: _toggleButtonStyle(scheme, active: _showLyrics),
              onPressed: () => setState(() => _showLyrics = !_showLyrics),
              icon: Icon(
                _showLyrics ? Icons.lyrics_rounded : Icons.lyrics_outlined,
                size: 22,
              ),
            ),
            if (materialYou)
              IconButton(
                tooltip: 'Shuffle',
                isSelected: state.shuffle != ShuffleMode.off,
                style: _toggleButtonStyle(
                  scheme,
                  active: state.shuffle != ShuffleMode.off,
                ),
                onPressed: () => controller.setShuffle(
                  state.shuffle == ShuffleMode.off
                      ? ShuffleMode.songs
                      : ShuffleMode.off,
                ),
                icon: const Icon(Icons.shuffle_rounded, size: 22),
              )
            else
              IconButton(
                tooltip: 'Favorite',
                isSelected: isFavorite,
                style: _toggleButtonStyle(
                  scheme,
                  active: isFavorite,
                  activeColor: const Color(0xFFE5534B),
                ),
                onPressed: toggleFavorite,
                icon: Icon(
                  isFavorite
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  size: 22,
                ),
              ),
            IconButton(
              tooltip: 'Sleep timer',
              isSelected:
                  state.sleepRemaining != null || state.sleepFinishesTrack,
              style: _toggleButtonStyle(
                scheme,
                active:
                    state.sleepRemaining != null || state.sleepFinishesTrack,
              ),
              onPressed: () => showSleepTimerSheet(context),
              icon: state.sleepRemaining != null
                  ? Text(
                      formatDuration(state.sleepRemaining!),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: scheme.primary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    )
                  : Icon(
                      state.sleepFinishesTrack
                          ? Icons.bedtime_rounded
                          : Icons.bedtime_outlined,
                      size: 22,
                    ),
            ),
            if (materialYou)
              IconButton(
                tooltip: 'Repeat',
                isSelected: state.repeat != RepeatMode.off,
                style: _toggleButtonStyle(
                  scheme,
                  active: state.repeat != RepeatMode.off,
                ),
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
              )
            else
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
    ];

    return NowPlayingBackground(
      theme: theme,
      artworkPath: song.artworkPath,
      playing: state.playing,
      child: SafeArea(
        child: editorial
            ? Column(
                children: [
                  EditorialTopBar(
                    onCollapse:
                        widget.onCollapse ?? () => Navigator.maybePop(context),
                    onMore: () => _showMoreSheet(context, song),
                    castButton: const CastButton(),
                    routeLabel: 'This device',
                    blurVariant: editorialBlur,
                  ),
                  if (isLandscape)
                    Expanded(
                      child: Row(
                        children: [
                          Expanded(flex: 5, child: artOrLyrics()),
                          Container(width: 1, color: paneDividerColor),
                          Expanded(
                            flex: 6,
                            child: Center(
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: editorialControls,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Expanded(flex: 5, child: artOrLyrics()),
                    ...editorialControls,
                  ],
                ],
              )
            : isLandscape
                ? Row(
                    children: [
                      Expanded(flex: 5, child: artOrLyrics()),
                      Container(width: 1, color: paneDividerColor),
                      Expanded(
                        flex: 6,
                        child: Column(
                          children: [
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: widget.onCollapse ??
                                  () => Navigator.maybePop(context),
                              child: Center(
                                child: Container(
                                  margin:
                                      const EdgeInsets.only(top: 8, bottom: 4),
                                  width: 38,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.4),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Center(
                                child: SingleChildScrollView(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: standardControls,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                : Column(
                    children: [
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: widget.onCollapse ??
                            () => Navigator.maybePop(context),
                        child: Center(
                          child: Container(
                            margin: const EdgeInsets.only(top: 8, bottom: 4),
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color:
                                  scheme.onSurfaceVariant.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                      ),
                      Expanded(flex: 5, child: artOrLyrics()),
                      ...standardControls,
                    ],
                  ),
      ),
    );
  }

  void _showSpeedSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => Consumer(
        builder: (context, ref, _) {
          final speed = ref.watch(settingsProvider).speed;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Playback speed',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${speed.toStringAsFixed(2)}×',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ],
                  ),
                  Slider(
                    value: speed.clamp(0.5, 2.0),
                    min: 0.5,
                    max: 2.0,
                    divisions: 30,
                    onChanged: (v) => ref
                        .read(settingsProvider.notifier)
                        .update((s) => s.copyWith(speed: v)),
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final preset in const [0.75, 1.0, 1.25, 1.5, 2.0])
                        ChoiceChip(
                          label: Text('$preset×'),
                          selected: (speed - preset).abs() < 0.02,
                          onSelected: (_) => ref
                              .read(settingsProvider.notifier)
                              .update((s) => s.copyWith(speed: preset)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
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
                  openArtistPicker(
                    context,
                    ref,
                    song.displayArtist,
                    beforeNavigate: widget.onCollapse ??
                        () => Navigator.maybePop(context),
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
                leading: const Icon(Icons.info_outline_rounded),
                title: const Text('Song details'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  showSongDetailsSheet(context, song);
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
    required this.editorialBlur,
    required this.flatArtwork,
    required this.artworkRadius,
    required this.controller,
    required this.onPageChanged,
  });

  final List<Song> songs;
  final int currentIndex;
  final bool playing;
  final bool editorial;
  final bool editorialBlur;
  final bool flatArtwork;
  final double artworkRadius;
  final PageController controller;
  final ValueChanged<int> onPageChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PageView.builder(
      controller: controller,
      itemCount: songs.length,
      onPageChanged: onPageChanged,
      itemBuilder: (context, index) {
        final item = songs[index];
        final active = index == currentIndex;
        return Center(
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: editorial ? 16 : 20,
              vertical: 8,
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dimension =
                    constraints.biggest.shortestSide.clamp(160.0, 360.0);
                final card = Container(
                  width: dimension,
                  height: dimension,
                  padding: editorial ? const EdgeInsets.all(8) : EdgeInsets.zero,
                  decoration: BoxDecoration(
                    color: editorial
                        ? (editorialBlur
                            ? Colors.transparent
                            : scheme.surfaceContainerHigh)
                        : null,
                    borderRadius: BorderRadius.circular(
                      editorial ? 28 : artworkRadius,
                    ),
                    border: editorialBlur
                        ? Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                            width: 0.5,
                          )
                        : null,
                    boxShadow: flatArtwork
                        ? null
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.34),
                              blurRadius: 24,
                              offset: const Offset(0, 12),
                            ),
                          ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(artworkRadius),
                    child: AlbumArtwork(
                      path: item.artworkPath,
                      label: item.displayAlbum,
                      size: editorial ? dimension - 16 : dimension,
                      borderRadius: artworkRadius,
                    ),
                  ),
                );
                if (editorial) return card;
                return AnimatedScale(
                  scale: (active && playing) ? 1.0 : 0.94,
                  duration: const Duration(milliseconds: 260),
                  curve: Curves.easeOutCubic,
                  child: card,
                );
              },
            ),
          ),
        );
      },
    );
  }
}

class _VolumeSlider extends ConsumerStatefulWidget {
  const _VolumeSlider({required this.volume, required this.onChanged});

  final double volume;
  final ValueChanged<double> onChanged;

  @override
  ConsumerState<_VolumeSlider> createState() => _VolumeSliderState();
}

class _VolumeSliderState extends ConsumerState<_VolumeSlider>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(playerControllerProvider.notifier).refreshSystemVolume();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      ref.read(playerControllerProvider.notifier).refreshSystemVolume();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final volume = widget.volume;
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
                onChanged: widget.onChanged,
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

class _Progress extends ConsumerStatefulWidget {
  const _Progress({
    required this.state,
    required this.song,
    required this.onSeek,
    this.compactTelemetry = false,
    this.squiggly = false,
  });

  final PlayerState state;
  final Song song;
  final Future<void> Function(Duration) onSeek;
  final bool compactTelemetry;
  final bool squiggly;

  @override
  ConsumerState<_Progress> createState() => _ProgressState();
}

class _ProgressState extends ConsumerState<_Progress> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final duration = widget.state.duration;
    final total = duration.inMilliseconds.toDouble();
    final current = widget.state.position.inMilliseconds.toDouble();
    final value = _dragValue ?? current.clamp(0, total <= 0 ? 1 : total).toDouble();
    final shown = Duration(milliseconds: value.round());
    final probed = (widget.song.bitrate == null ||
            widget.song.sampleRate == null)
        ? ref.watch(songAudioSpecsProvider(widget.song.path)).valueOrNull
        : null;
    final telemetry = formatAudioTelemetry(widget.song, probed);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3.5,
              trackShape: widget.squiggly ? const _SquigglyTrackShape() : null,
              thumbShape: widget.squiggly
                  ? const _VerticalBarThumbShape()
                  : const RoundSliderThumbShape(enabledThumbRadius: 6.5),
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
                        fontSize: widget.compactTelemetry ? 11 : 12,
                        letterSpacing: widget.compactTelemetry ? 0.45 : 0,
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                if (ref.watch(settingsProvider).showSongInfo &&
                    telemetry.isNotEmpty)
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
                        fontSize: widget.compactTelemetry ? 11 : 12,
                        letterSpacing: widget.compactTelemetry ? 0.45 : 0,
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
            style: _toggleButtonStyle(
              scheme,
              active: state.repeat != RepeatMode.off,
            ),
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
                  : AnimatedPlayPauseIcon(
                      playing: state.playing,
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
            style: _toggleButtonStyle(
              scheme,
              active: state.shuffle != ShuffleMode.off,
            ),
            onPressed: () => controller.setShuffle(
              state.shuffle == ShuffleMode.off
                  ? ShuffleMode.songs
                  : ShuffleMode.off,
            ),
            icon: const Icon(Icons.shuffle_rounded, size: 22),
          ),
        ],
      ),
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
    if (widget.song.id != oldWidget.song.id) {
      _lastIndex = -1;
      _userScrolling = false;
    }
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
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: async.valueOrNull != null
                      ? Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              async.valueOrNull!.provider,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ),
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          result.error ?? 'No lyrics available',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        if (result.providerErrorSummary != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            result.providerErrorSummary!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ],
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
      isScrollControlled: true,
      builder: (_) => const SleepTimerDialSheet(),
    );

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

/// Shared illuminated button style for active toggles (shuffle, repeat, lyrics,
/// sleep timer, favourite) across Now Playing themes.
ButtonStyle _toggleButtonStyle(
  ColorScheme scheme, {
  required bool active,
  Color? activeColor,
}) {
  final tint = activeColor ?? scheme.primary;
  return IconButton.styleFrom(
    foregroundColor: active ? tint : scheme.onSurfaceVariant,
    backgroundColor: active ? tint.withValues(alpha: 0.22) : null,
    shape: const StadiumBorder(),
  );
}

/// ReplayGain state label used by the settings screen.
String replayGainLabel(ReplayGainMode mode) => switch (mode) {
      ReplayGainMode.off => 'Off',
      ReplayGainMode.track => 'Track',
      ReplayGainMode.album => 'Album',
    };

class _SquigglyTrackShape extends RoundedRectSliderTrackShape {
  const _SquigglyTrackShape();

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isDiscrete = false,
    bool isEnabled = false,
    double additionalActiveTrackHeight = 2,
  }) {
    final trackRect = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final canvas = context.canvas;
    final activePaint = Paint()
      ..color = sliderTheme.activeTrackColor ?? Colors.white
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final inactivePaint = Paint()
      ..color = sliderTheme.inactiveTrackColor ?? Colors.white24
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final midY = trackRect.center.dy;
    final thumbX = thumbCenter.dx.clamp(trackRect.left, trackRect.right);

    if (thumbX > trackRect.left) {
      final path = Path()..moveTo(trackRect.left, midY);
      const wavelength = 16.0;
      const amplitude = 3.0;
      for (var x = trackRect.left; x <= thumbX; x += 2.0) {
        final y = midY +
            math.sin((x - trackRect.left) / wavelength * 2 * math.pi) *
                amplitude;
        path.lineTo(x, y);
      }
      canvas.drawPath(path, activePaint);
    }

    if (thumbX < trackRect.right) {
      canvas.drawLine(
        Offset(thumbX, midY),
        Offset(trackRect.right, midY),
        inactivePaint,
      );
    }
  }
}

class _VerticalBarThumbShape extends SliderComponentShape {
  const _VerticalBarThumbShape();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(6, 18);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final paint = Paint()
      ..color = sliderTheme.thumbColor ?? Colors.white
      ..style = PaintingStyle.fill;
    final rrect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 3.5, height: 16),
      const Radius.circular(2),
    );
    context.canvas.drawRRect(rrect, paint);
  }
}
