import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../library/data/library_providers.dart';
import '../../tags/data/tag_io.dart';
import '../presentation/sliding_player_overlay.dart';
import 'now_playing_widget.dart';
import 'playback_channel.dart';
import 'player_controller.dart';

/// Bridges the single Flutter player to the OS media surfaces.
///
/// On Android the native [PlaybackService] owns a MediaSession for the
/// notification, Bluetooth, Android Auto and Wear OS. On iOS the app delegate
/// owns the Now Playing info and the remote command centre. Both push the
/// current song and state from here and route their transport commands back to
/// [PlayerController]; commands never touch the audio engine directly, so there
/// is one playback path.
///
/// macOS and Windows have no in-process media session, but the WidgetKit
/// extensions and the Windows transport controls still need the same snapshot,
/// so every target also feeds [nowPlayingWidgetProvider].
final nativeMediaSessionProvider = Provider<void>((ref) {
  if (Platform.isAndroid) {
    _bind(ref, const MethodChannel('com.sayuri/playback'), withLibrary: true);
  } else if (Platform.isIOS) {
    _bind(ref, const MethodChannel('com.sayuri/ios-playback'), withLibrary: false);
  }
  ref.watch(nowPlayingWidgetProvider);
});

/// Applies one transport command a native surface sent.
///
/// Shared by the media session and the widget channels so a widget tap and a
/// headset button take exactly the same path into the player.
Future<void> handleNativePlaybackCommand(
  Ref ref,
  String action,
  Object? argument,
) async {
  final controller = ref.read(playerControllerProvider.notifier);
  final canonical = canonicalTransportAction(action);
  if (canonical == null) return;
  switch (canonical) {
    case 'play':
      await controller.resume();
    case 'pause':
      await controller.pause();
    case 'toggle':
      await controller.toggle();
    case 'next':
      await controller.skipToNext();
    case 'previous':
      await controller.skipToPrevious();
    case 'favorite':
      final song = ref.read(playerControllerProvider).current;
      if (song != null) {
        await ref.read(libraryActionsProvider).toggleFavorite(song);
      }
    case 'seek':
      final ms = argument is num ? argument.toInt() : 0;
      await controller.seek(Duration(milliseconds: ms));
    case 'headsetConnected':
      // Auto-play on headset/Bluetooth connect (G40) resumes an already-loaded
      // track; it never starts a new queue by itself.
      final state = ref.read(playerControllerProvider);
      if (shouldAutoPlayOnHeadset(
        enabled: ref.read(settingsProvider).autoPlayOnHeadset,
        hasSong: state.hasSong,
        playing: state.playing,
      )) {
        await controller.resume();
      }
    case 'audioBecomingNoisy':
      await controller.handleAudioBecomingNoisy();
    case 'audioFocusLost':
      await controller.handleAudioFocusLost();
    case 'audioFocusLostTransient':
      await controller.handleAudioFocusLostTransient();
    case 'audioFocusDuck':
      await controller.handleAudioFocusDuck();
    case 'audioFocusGain':
      await controller.handleAudioFocusGain();
    case 'playId':
      final id = '$argument';
      final songs = await ref.read(allSongsProvider.future);
      for (final song in songs) {
        if (song.id.toString() == id) {
          await controller.playSong(song, context: songs);
          break;
        }
      }
    case 'handoff':
      if (argument is! Map) break;
      final path = argument['path'] as String? ?? '';
      if (path.isEmpty) break;
      final positionMs = (argument['positionMs'] as num?)?.toInt() ?? 0;
      Song? target;
      final songs = await ref.read(allSongsProvider.future);
      for (final song in songs) {
        if (song.path == path) {
          target = song;
          break;
        }
      }
      if (target == null) {
        final file = File(path);
        final tags = await file.exists() ? TagIO.read(file) : const AudioTags();
        final fallbackTitle = path.split('/').last;
        target = Song(
          id: -path.hashCode.abs() - 1,
          path: path,
          title: (argument['title'] as String?)?.trim().isNotEmpty == true
              ? (argument['title'] as String).trim()
              : (tags.title ?? fallbackTitle),
          artist: (argument['artist'] as String?) ?? tags.artist,
          album: (argument['album'] as String?) ?? tags.album,
          duration: tags.duration ?? Duration.zero,
          sampleRate: tags.sampleRate,
          bitrate: tags.bitrate,
          channels: tags.channels,
          format: tags.container,
        );
      }
      await controller.playSong(target);
      if (positionMs > 0) {
        await controller.seek(Duration(milliseconds: positionMs));
      }
      sayuriOverlayKey.currentState?.expand();
  }
}

void _bind(Ref ref, MethodChannel channel, {required bool withLibrary}) {
  channel.setMethodCallHandler((call) async {
    final arguments = (call.arguments as Map?) ?? const {};
    switch (call.method) {
      case 'command':
        await handleNativePlaybackCommand(
          ref,
          '${arguments['action'] ?? ''}',
          arguments['argument'],
        );
      case 'systemVolumeChanged':
        final vol = (arguments['volume'] as num?)?.toDouble();
        if (vol != null) {
          ref.read(playerControllerProvider.notifier).syncSystemVolume(vol);
        }
      case 'requestLibrary':
        if (!withLibrary) break;
        final songs = await ref.read(allSongsProvider.future);
        await channel.invokeMethod<void>('library', {
          'items': [
            for (final song in songs)
              {
                'id': song.id.toString(),
                'title': song.title,
                'artist': song.displayArtist,
                'album': song.album,
                'durationMs': song.duration.inMilliseconds,
              },
          ],
        });
    }
    return null;
  });

  if (withLibrary) {
    unawaited(
      channel.invokeMethod<double>('getSystemVolume').then(
        (vol) {
          if (vol != null) {
            ref.read(playerControllerProvider.notifier).syncSystemVolume(vol);
          }
        },
        onError: (_) {},
      ),
    );
    unawaited(
      channel.invokeMethod<Map<Object?, Object?>>('consumePendingHandoff').then(
        (pending) async {
          if (pending != null) {
            await handleNativePlaybackCommand(ref, 'handoff', pending);
          }
        },
        onError: (_) {},
      ),
    );
  }

  var lastKey = '';
  var lastPlaying = false;
  var lastFavorite = false;
  var lastHasSong = false;
  var lastPositionSec = -1;

  ref.listen(playerControllerProvider, (previous, next) {
    final song = next.current;
    final hasSong = song != null;
    final key = song == null
        ? ''
        : '${song.id}|${song.title}|${song.displayArtist}|${song.album}|${song.artworkPath}';
    final isFavorite = song?.isFavorite ?? false;
    final posSec = next.position.inSeconds;

    final metadataChanged = hasSong != lastHasSong ||
        key != lastKey ||
        next.playing != lastPlaying ||
        isFavorite != lastFavorite;
    final positionTick = next.playing && posSec != lastPositionSec;

    if (!metadataChanged && !positionTick) return;

    lastHasSong = hasSong;
    lastKey = key;
    lastPlaying = next.playing;
    lastFavorite = isFavorite;
    lastPositionSec = posSec;
    unawaited(
      channel.invokeMethod<void>('state', mediaStatePayload(next)).then(
        (_) {},
        onError: (_) {},
      ),
    );
  }, fireImmediately: true);

  if (withLibrary) {
    // Lock-screen cover visibility and blur (G39).
    ref.listen(
      settingsProvider.select(
        (s) => (s.lockscreenArtwork, s.lockscreenBlur),
      ),
      (previous, next) {
        PlaybackChannel.instance.pushDisplayOptions(
          showArtwork: next.$1,
          blurArtwork: next.$2,
        );
      },
      fireImmediately: true,
    );
  }
}

/// The state payload the OS media surfaces receive.
///
/// Pure so the fields the Android widget, notification and iOS Now Playing
/// info depend on — including the artwork path the widget draws — are covered
/// by a unit test.
Map<String, Object?> mediaStatePayload(PlayerState state) {
  final song = state.current;
  return {
    'hasSong': song != null,
    'title': song?.title ?? '',
    'artist': song?.displayArtist ?? '',
    'album': song?.album ?? '',
    'artworkPath': song?.artworkPath ?? '',
    'songPath': song?.path ?? '',
    'durationMs': (song?.duration ?? Duration.zero).inMilliseconds,
    'positionMs': state.position.inMilliseconds,
    'playing': state.playing,
    'isFavorite': song?.isFavorite ?? false,
  };
}
