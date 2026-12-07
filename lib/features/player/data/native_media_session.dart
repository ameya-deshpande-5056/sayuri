import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/data/library_providers.dart';
import 'now_playing_widget.dart';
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
  switch (action) {
    case 'play':
    case 'resume':
      await controller.resume();
    case 'pause':
    case 'stop':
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
    case 'playId':
      final id = '$argument';
      final songs = await ref.read(allSongsProvider.future);
      for (final song in songs) {
        if (song.id.toString() == id) {
          await controller.playSong(song, context: songs);
          break;
        }
      }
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
      case 'requestLibrary':
        if (!withLibrary) break;
        final songs =
            (await ref.read(allSongsProvider.future)).take(500).toList();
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

  ref.listen(playerControllerProvider, (previous, next) {
    channel.invokeMethod<void>('state', mediaStatePayload(next));
  }, fireImmediately: true);
}

/// The state payload the OS media surfaces receive.
///
/// Pure so the fields the Android widget, notification and iOS Now Playing
/// info depend on — including the artwork path the widget draws — are covered
/// by a unit test.
Map<String, Object?> mediaStatePayload(PlayerState state) {
  final song = state.current;
  return {
    'title': song?.title ?? '',
    'artist': song?.displayArtist ?? '',
    'album': song?.album ?? '',
    'artworkPath': song?.artworkPath ?? '',
    'durationMs': (song?.duration ?? Duration.zero).inMilliseconds,
    'positionMs': state.position.inMilliseconds,
    'playing': state.playing,
    'isFavorite': song?.isFavorite ?? false,
  };
}
