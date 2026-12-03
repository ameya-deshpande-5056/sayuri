import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../library/data/library_providers.dart';
import 'player_controller.dart';

/// Bridges the single Flutter player to Android's media surfaces.
///
/// The native [PlaybackService] owns a MediaSession for the notification,
/// Bluetooth, Android Auto and Wear OS; this bridge pushes the current song and
/// state to it and routes its transport commands back to [PlayerController].
/// Commands never touch the audio engine directly, so there is one playback path.
final nativeMediaSessionProvider = Provider<void>((ref) {
  if (!Platform.isAndroid) return;
  const channel = MethodChannel('com.sayuri/playback');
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
    final song = next.current;
    channel.invokeMethod<void>('state', {
      'title': song?.title ?? '',
      'artist': song?.displayArtist ?? '',
      'album': song?.album ?? '',
      'durationMs': (song?.duration ?? Duration.zero).inMilliseconds,
      'positionMs': next.position.inMilliseconds,
      'playing': next.playing,
    });
  }, fireImmediately: true);
});
