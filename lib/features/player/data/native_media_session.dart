import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/data/library_providers.dart';
import 'player_controller.dart';

/// Bridges the single Flutter player to the OS media surfaces.
///
/// On Android the native [PlaybackService] owns a MediaSession for the
/// notification, Bluetooth, Android Auto and Wear OS. On iOS the app delegate
/// owns the Now Playing info and the remote command centre. Both push the
/// current song and state from here and route their transport commands back to
/// [PlayerController]; commands never touch the audio engine directly, so there
/// is one playback path.
final nativeMediaSessionProvider = Provider<void>((ref) {
  if (Platform.isAndroid) {
    _bind(ref, const MethodChannel('com.sayuri/playback'), withLibrary: true);
  } else if (Platform.isIOS) {
    _bind(ref, const MethodChannel('com.sayuri/ios-playback'), withLibrary: false);
  }
});

void _bind(Ref ref, MethodChannel channel, {required bool withLibrary}) {
  final controller = ref.read(playerControllerProvider.notifier);

  channel.setMethodCallHandler((call) async {
    switch (call.method) {
      case 'command':
        final arguments = (call.arguments as Map?) ?? const {};
        final action = arguments['action'] as String? ?? '';
        final argument = arguments['argument'];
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
  };
}
