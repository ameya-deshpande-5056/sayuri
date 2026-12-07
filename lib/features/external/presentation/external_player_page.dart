import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../tags/data/tag_io.dart';

/// A lightweight standalone player for `audio/*` intents.
///
/// The Android manifest forwards `ACTION_VIEW` for audio files to this route,
/// so opening a file from a file manager or another app plays it without
/// touching the main library queue.
class ExternalPlayerPage extends StatefulWidget {
  const ExternalPlayerPage({super.key, required this.path, this.title});

  final String path;
  final String? title;

  @override
  State<ExternalPlayerPage> createState() => _ExternalPlayerPageState();
}

class _ExternalPlayerPageState extends State<ExternalPlayerPage> {
  final AudioPlayer _player = AudioPlayer();
  StreamSubscription<PlayerState>? _subscription;
  StreamSubscription<Duration>? _positionSubscription;
  String _title = '';
  String _artist = '';
  Duration _duration = Duration.zero;
  Duration _position = Duration.zero;
  bool _playing = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _open();
  }

  @override
  void didUpdateWidget(covariant ExternalPlayerPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) {
      _subscription?.cancel();
      _positionSubscription?.cancel();
      _open();
    }
  }

  Future<void> _open() async {
    final path = widget.path;
    final file = File(path);
    try {
      if (!await file.exists()) {
        setState(() => _error = 'This file no longer exists.');
        return;
      }
      final tags = TagIO.read(file);
      _title = widget.title ?? tags.title ?? path.split('/').last;
      _artist = tags.artist ?? '';
      _duration = tags.duration ?? Duration.zero;
      final duration = await _player.setFilePath(path);
      _duration = duration ?? _duration;
      await _player.play();
      _subscription = _player.playerStateStream.listen((state) {
        if (!mounted) return;
        setState(() {
          _playing = state.playing;
          _position = _player.position;
        });
      });
      _positionSubscription = _player.positionStream.listen((position) {
        if (!mounted) return;
        setState(() => _position = position);
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not open this file: $error');
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _positionSubscription?.cancel();
    _player.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('External player')),
      body: _error != null
          ? EmptyState(
              icon: Icons.error_outline_rounded,
              title: 'Cannot play this file',
              message: _error,
            )
          : Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AlbumArtwork(
                    label: _title,
                    size: (MediaQuery.sizeOf(context).width - 96).clamp(160.0, 320.0),
                    borderRadius: 24,
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  if (_artist.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      _artist,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Slider(
                    value: _position.inMilliseconds
                        .clamp(0, _duration.inMilliseconds == 0 ? 1 : _duration.inMilliseconds)
                        .toDouble(),
                    max: _duration.inMilliseconds == 0
                        ? 1
                        : _duration.inMilliseconds.toDouble(),
                    onChanged: (value) =>
                        _player.seek(Duration(milliseconds: value.round())),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(formatDuration(_position)),
                      Text(formatDuration(_duration)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () async {
                      if (_playing) {
                        await _player.pause();
                      } else {
                        await _player.play();
                      }
                    },
                    style: FilledButton.styleFrom(
                      shape: const CircleBorder(),
                      padding: const EdgeInsets.all(20),
                    ),
                    child: Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    widget.path,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
    );
  }
}
