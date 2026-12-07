import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../tags/data/tag_io.dart';
import 'inline_slider.dart';

/// Abstraction over the popup player's audio backend so widget tests can drive
/// [ExternalPlayerPage] without touching native audio plugins.
abstract class ExternalAudioBackend {
  Future<Duration?> setFilePath(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Duration get position;
  Stream<Duration> get positionStream;
  Stream<bool> get playingStream;
  Future<void> dispose();
}

class _JustAudioBackend implements ExternalAudioBackend {
  final AudioPlayer _player = AudioPlayer();

  @override
  Future<Duration?> setFilePath(String path) => _player.setFilePath(path);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Duration get position => _player.position;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<bool> get playingStream =>
      _player.playerStateStream.map((s) => s.playing).distinct();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Floating popup player for external `ACTION_VIEW` audio intents (G24).
///
/// Renders a centered Material 3 card over a dimmed transparent scrim with
/// compact and expanded layouts, `-10s` / `+10s` skip buttons, audio format
/// chips, swipe-down-to-dismiss, and a handoff CTA into Sayuri's main player.
class ExternalPlayerPage extends StatefulWidget {
  const ExternalPlayerPage({
    super.key,
    required this.path,
    this.title,
    this.backendFactory,
  });

  final String path;
  final String? title;
  final ExternalAudioBackend Function()? backendFactory;

  @override
  State<ExternalPlayerPage> createState() => _ExternalPlayerPageState();
}

class _ExternalPlayerPageState extends State<ExternalPlayerPage>
    with SingleTickerProviderStateMixin {
  static const _channel = MethodChannel('com.sayuri/external_player');
  static const _maxDim = 0.6;
  static const _dismissThreshold = 140.0;
  static const _dismissVelocity = 1800.0;

  late ExternalAudioBackend _backend;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<Duration>? _positionSub;
  late final AnimationController _dragAnimController;
  Animation<double>? _dragAnimation;

  String _title = '';
  String _artist = 'Unknown Artist';
  String _album = '';
  Uint8List? _artwork;
  List<String> _formatChips = const [];
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _playing = false;
  bool _expanded = false;
  bool _isDraggingSlider = false;
  double _dragOffsetY = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _backend = widget.backendFactory?.call() ?? _JustAudioBackend();
    _dragAnimController = AnimationController(vsync: this)
      ..addListener(() {
        final anim = _dragAnimation;
        if (anim != null && mounted) {
          setState(() => _dragOffsetY = anim.value);
        }
      });
    _open();
  }

  @override
  void didUpdateWidget(covariant ExternalPlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _playingSub?.cancel();
      _positionSub?.cancel();
      _open();
    }
  }

  Future<void> _open() async {
    final path = widget.path;
    final file = File(path);
    try {
      if (!file.existsSync()) {
        if (!mounted) return;
        setState(() => _error = 'This file no longer exists.');
        return;
      }

      var tags = const AudioTags();
      try {
        tags = TagIO.read(file);
      } catch (_) {
        // Fall back to intent title / filename if tag parsing fails.
      }
      final fileSizeBytes = file.lengthSync();
      final fallbackTitle = path.split('/').last;
      final rawTitle = (tags.title?.trim().isNotEmpty == true)
          ? tags.title!.trim()
          : (widget.title?.trim().isNotEmpty == true
              ? widget.title!.trim()
              : fallbackTitle);
      final artist = (tags.artist?.trim().isNotEmpty == true)
          ? tags.artist!.trim()
          : 'Unknown Artist';

      final ext = path.contains('.') ? path.split('.').last.toUpperCase() : '';
      final container = tags.container?.trim();
      final codecChip = (container != null &&
              container.isNotEmpty &&
              container.toLowerCase() != 'unknown' &&
              !container.toUpperCase().startsWith('ID3') &&
              !container.toUpperCase().startsWith('APE'))
          ? container.toUpperCase()
          : ext;
      final chips = <String>[
        if (codecChip.isNotEmpty) codecChip,
        if (tags.sampleRate != null && tags.sampleRate! > 0)
          _formatSampleRate(tags.sampleRate!),
        if (fileSizeBytes > 0) formatBytes(fileSizeBytes),
      ];

      if (!mounted) return;
      setState(() {
        _error = null;
        _title = rawTitle.isEmpty ? '-' : rawTitle;
        _artist = artist;
        _album = tags.album ?? '';
        _artwork = tags.artwork;
        _formatChips = chips;
        _duration = tags.duration ?? Duration.zero;
        _position = Duration.zero;
      });

      final probedDuration = await _backend.setFilePath(path);
      if (!mounted) return;
      if (probedDuration != null && probedDuration > Duration.zero) {
        setState(() => _duration = probedDuration);
      }

      _playingSub = _backend.playingStream.listen((playing) {
        if (!mounted) return;
        setState(() => _playing = playing);
      });
      _positionSub = _backend.positionStream.listen((pos) {
        if (!mounted || _isDraggingSlider) return;
        setState(() => _position = pos);
      });

      await _backend.play();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not open this file: $error');
    }
  }

  static String _formatSampleRate(int hz) {
    final khz = hz / 1000.0;
    if (khz % 1.0 == 0.0) {
      return '${khz.toInt()} kHz';
    }
    return '${khz.toStringAsFixed(1)} kHz';
  }

  @override
  void dispose() {
    _dragAnimController.dispose();
    _playingSub?.cancel();
    _positionSub?.cancel();
    unawaited(_backend.dispose());
    super.dispose();
  }

  Future<void> _closePopup() async {
    try {
      await _channel.invokeMethod<void>('close');
    } catch (_) {
      if (mounted) Navigator.of(context).maybePop();
    }
  }

  Future<void> _openInSayuri() async {
    final posMs = _position.inMilliseconds;
    await _backend.pause();
    try {
      await _channel.invokeMethod<bool>('openInSayuri', {
        'path': widget.path,
        'title': _title,
        'artist': _artist,
        'album': _album,
        'positionMs': posMs,
      });
    } catch (_) {
      await _closePopup();
    }
  }

  Future<void> _seekBy(Duration delta) async {
    final maxMs = _duration.inMilliseconds;
    final targetMs = (_position + delta).inMilliseconds.clamp(
          0,
          maxMs > 0 ? maxMs : 0,
        );
    final target = Duration(milliseconds: targetMs);
    setState(() => _position = target);
    await _backend.seek(target);
  }

  void _onHandleDragUpdate(DragUpdateDetails details) {
    _dragAnimController.stop();
    setState(() {
      _dragOffsetY = (_dragOffsetY + details.delta.dy).clamp(0.0, 1000.0);
    });
  }

  void _onHandleDragEnd(DragEndDetails details) {
    final velocityY = details.velocity.pixelsPerSecond.dy;
    if (_dragOffsetY > _dismissThreshold || velocityY > _dismissVelocity) {
      final screenHeight = MediaQuery.sizeOf(context).height;
      final target = screenHeight > _dragOffsetY + 1
          ? screenHeight
          : _dragOffsetY + 1;
      _dragAnimController.duration = const Duration(milliseconds: 220);
      _dragAnimation = Tween<double>(begin: _dragOffsetY, end: target).animate(
        CurvedAnimation(
          parent: _dragAnimController,
          curve: Curves.easeOutCubic,
        ),
      );
      _dragAnimController.forward(from: 0).whenComplete(_closePopup);
    } else {
      _dragAnimController.duration = const Duration(milliseconds: 200);
      _dragAnimation = Tween<double>(begin: _dragOffsetY, end: 0).animate(
        CurvedAnimation(
          parent: _dragAnimController,
          curve: Curves.easeOutCubic,
        ),
      );
      _dragAnimController.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dimAlpha =
        ((1.0 - (_dragOffsetY / _dismissThreshold)) * _maxDim).clamp(
      0.0,
      _maxDim,
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            key: const Key('external_scrim'),
            behavior: HitTestBehavior.opaque,
            onTap: _closePopup,
            child: ColoredBox(
              color: Colors.black.withValues(alpha: dimAlpha),
            ),
          ),
          SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 450),
                  child: Transform.translate(
                    offset: Offset(0, _dragOffsetY),
                    child: Material(
                      color: scheme.surfaceContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                        side: BorderSide(
                          color: scheme.outlineVariant.withValues(alpha: 0.6),
                          width: 1,
                        ),
                      ),
                      elevation: 0,
                      clipBehavior: Clip.antiAlias,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              key: const Key('external_drag_handle'),
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragUpdate: _onHandleDragUpdate,
                              onVerticalDragEnd: _onHandleDragEnd,
                              child: Padding(
                                padding: const EdgeInsets.only(
                                  top: 2,
                                  bottom: 8,
                                  left: 48,
                                  right: 48,
                                ),
                                child: Container(
                                  width: 34,
                                  height: 4,
                                  decoration: BoxDecoration(
                                    color: scheme.onSurfaceVariant
                                        .withValues(alpha: 0.55),
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                              ),
                            ),
                            _buildEyebrowRow(scheme),
                            const SizedBox(height: 14),
                            if (_error != null)
                              _buildErrorBody(scheme)
                            else
                              AnimatedSize(
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOutCubic,
                                alignment: Alignment.topCenter,
                                child: AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 300),
                                  switchInCurve: const Interval(0.5, 1.0),
                                  switchOutCurve: const Interval(0.0, 0.5),
                                  child: _expanded
                                      ? _buildExpandedBody(scheme)
                                      : _buildCompactBody(scheme),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEyebrowRow(ColorScheme scheme) {
    return Row(
      children: [
        Icon(
          Icons.music_note_rounded,
          size: 14,
          color: scheme.onSurfaceVariant,
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            'PLAYING FROM FILES',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              letterSpacing: 1.6,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _TonalIconButton(
          key: const Key('external_expand_collapse'),
          size: 34,
          iconSize: 20,
          icon: _expanded
              ? Icons.close_fullscreen_rounded
              : Icons.open_in_full_rounded,
          onPressed: () => setState(() => _expanded = !_expanded),
        ),
        const SizedBox(width: 8),
        _TonalIconButton(
          key: const Key('external_close'),
          size: 34,
          iconSize: 18,
          icon: Icons.close_rounded,
          onPressed: _closePopup,
        ),
      ],
    );
  }

  Widget _buildErrorBody(ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 40,
            color: scheme.error,
          ),
          const SizedBox(height: 12),
          Text(
            _error ?? 'Cannot play this file',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactBody(ColorScheme scheme) {
    return Column(
      key: const ValueKey('compact_body'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _ArtworkBox(
              size: 56,
              borderRadius: 16,
              artwork: _artwork,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  MarqueeText(
                    _title,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.5,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  MarqueeText(
                    _artist,
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _buildSeekSection(scheme, labelGap: 6),
        const SizedBox(height: 16),
        _buildTransportRow(
          scheme,
          skipSize: 46,
          skipIconSize: 26,
          playSize: 58,
          playIconSize: 30,
          gap: 18,
        ),
        const SizedBox(height: 16),
        _buildOpenButton(
          scheme,
          height: 46,
          radius: 999,
          fontSize: 14,
          iconSize: 17,
        ),
      ],
    );
  }

  Widget _buildExpandedBody(ColorScheme scheme) {
    return Column(
      key: const ValueKey('expanded_body'),
      mainAxisSize: MainAxisSize.min,
      children: [
        _ArtworkBox(
          size: 150,
          borderRadius: 24,
          artwork: _artwork,
        ),
        const SizedBox(height: 16),
        MarqueeText(
          _title,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 25,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.75,
            color: scheme.onSurface,
          ),
        ),
        const SizedBox(height: 4),
        MarqueeText(
          _artist,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 14,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (_formatChips.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final chip in _formatChips)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    chip,
                    style: TextStyle(
                      fontSize: 10,
                      letterSpacing: 0.4,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        _buildSeekSection(scheme, labelGap: 8),
        const SizedBox(height: 18),
        _buildTransportRow(
          scheme,
          skipSize: 50,
          skipIconSize: 28,
          playSize: 64,
          playIconSize: 32,
          gap: 22,
        ),
        const SizedBox(height: 18),
        _buildOpenButton(
          scheme,
          height: 52,
          radius: 16,
          fontSize: 15,
          iconSize: 19,
        ),
      ],
    );
  }

  Widget _buildSeekSection(ColorScheme scheme, {required double labelGap}) {
    final maxMs = _duration.inMilliseconds;
    final posMs = _position.inMilliseconds.clamp(0, maxMs > 0 ? maxMs : 0);
    final remaining = Duration(milliseconds: (maxMs - posMs).clamp(0, maxMs));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        InlineSlider(
          value: posMs.toDouble(),
          max: maxMs > 0 ? maxMs.toDouble() : 1.0,
          onDragging: (val) {
            setState(() {
              _isDraggingSlider = true;
              _position = Duration(milliseconds: val.round());
            });
          },
          onCommitted: (val) async {
            final target = Duration(milliseconds: val.round());
            setState(() {
              _isDraggingSlider = false;
              _position = target;
            });
            await _backend.seek(target);
          },
        ),
        SizedBox(height: labelGap),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              formatDuration(_position),
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.48,
                color: scheme.onSurface,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              '-${formatDuration(remaining)}',
              style: TextStyle(
                fontSize: 12,
                letterSpacing: 0.48,
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTransportRow(
    ColorScheme scheme, {
    required double skipSize,
    required double skipIconSize,
    required double playSize,
    required double playIconSize,
    required double gap,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _TonalIconButton(
          key: const Key('external_back10'),
          size: skipSize,
          iconSize: skipIconSize,
          icon: Icons.replay_10_rounded,
          onPressed: () => _seekBy(const Duration(seconds: -10)),
        ),
        SizedBox(width: gap),
        SizedBox(
          width: playSize,
          height: playSize,
          child: FilledButton(
            key: const Key('external_play_pause'),
            onPressed: () async {
              if (_playing) {
                await _backend.pause();
              } else {
                await _backend.play();
              }
            },
            style: FilledButton.styleFrom(
              padding: EdgeInsets.zero,
              shape: const CircleBorder(),
              backgroundColor: scheme.primary,
              foregroundColor: scheme.onPrimary,
              elevation: 0,
            ),
            child: Icon(
              _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
              size: playIconSize,
            ),
          ),
        ),
        SizedBox(width: gap),
        _TonalIconButton(
          key: const Key('external_fwd10'),
          size: skipSize,
          iconSize: skipIconSize,
          icon: Icons.forward_10_rounded,
          onPressed: () => _seekBy(const Duration(seconds: 10)),
        ),
      ],
    );
  }

  Widget _buildOpenButton(
    ColorScheme scheme, {
    required double height,
    required double radius,
    required double fontSize,
    required double iconSize,
  }) {
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FilledButton.tonalIcon(
        key: const Key('external_open_in_app'),
        onPressed: _openInSayuri,
        style: FilledButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHighest,
          foregroundColor: scheme.onSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
        icon: Icon(Icons.open_in_new_rounded, size: iconSize),
        label: Text(
          'Open in Sayuri',
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _TonalIconButton extends StatelessWidget {
  const _TonalIconButton({
    super.key,
    required this.size,
    required this.iconSize,
    required this.icon,
    required this.onPressed,
  });

  final double size;
  final double iconSize;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: size,
      height: size,
      child: IconButton(
        onPressed: onPressed,
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(
          backgroundColor: scheme.surfaceContainerHighest,
          foregroundColor: scheme.onSurface,
          shape: const CircleBorder(),
        ),
        icon: Icon(icon, size: iconSize),
      ),
    );
  }
}

class _ArtworkBox extends StatelessWidget {
  const _ArtworkBox({
    required this.size,
    required this.borderRadius,
    required this.artwork,
  });

  final double size;
  final double borderRadius;
  final Uint8List? artwork;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final art = artwork;
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: size,
        height: size,
        color: scheme.surfaceContainerHigh,
        child: art != null && art.isNotEmpty
            ? Image.memory(
                art,
                width: size,
                height: size,
                fit: BoxFit.cover,
              )
            : Center(
                child: Icon(
                  Icons.music_note_rounded,
                  size: (size * 0.46).clamp(18.0, 48.0),
                  color: scheme.onSurfaceVariant,
                ),
              ),
      ),
    );
  }
}
