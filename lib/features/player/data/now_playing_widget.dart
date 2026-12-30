import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'native_media_session.dart';
import 'player_controller.dart';

/// The channel the Apple and Windows now-playing surfaces talk on.
///
/// Android's widget runs inside the app process and keeps using
/// `com.sayuri/playback`. A WidgetKit extension runs in a separate process and
/// the Windows media flyout is owned by the shell, so neither can read the
/// Flutter player: the app pushes one small snapshot into a shared store
/// instead, and both native sides render from that.
const nowPlayingChannelName = 'com.sayuri/now-playing';

/// The snapshot the WidgetKit extensions and the Windows transport controls
/// render.
///
/// Pure, so the fields the native sides depend on — including the artwork path
/// they copy into the shared container — are covered by a unit test.
Map<String, Object?> nowPlayingSnapshot(PlayerState state) {
  final song = state.current;
  final queue = state.queue;
  return {
    'version': 1,
    'title': song?.title ?? '',
    'artist': song?.displayArtist ?? '',
    'album': song?.album ?? '',
    'artworkPath': song?.artworkPath ?? '',
    'durationMs': (song?.duration ?? Duration.zero).inMilliseconds,
    'positionMs': state.position.inMilliseconds,
    'playing': state.playing,
    // Widget transport rows grey out a button the queue cannot honour.
    'canSkipNext': queue.nextSong != null,
    'canSkipPrevious': queue.hasPrevious,
  };
}

/// Feeds [nowPlayingChannelName] from the single Flutter player.
///
/// Registered by [nativeMediaSessionProvider] on every target; the channel is
/// only touched where a native surface exists (iOS/macOS WidgetKit, Windows
/// SMTC, Linux MPRIS2 D-Bus), so desktop test runs stay silent.
final nowPlayingWidgetProvider = Provider<void>((ref) {
  if (!Platform.isIOS &&
      !Platform.isMacOS &&
      !Platform.isWindows &&
      !Platform.isLinux) {
    return;
  }
  const channel = MethodChannel(nowPlayingChannelName);

  channel.setMethodCallHandler((call) async {
    if (call.method != 'command') return null;
    final arguments = (call.arguments as Map?) ?? const {};
    await handleNativePlaybackCommand(
      ref,
      '${arguments['action'] ?? ''}',
      arguments['argument'],
    );
    return null;
  });

  // The player ticks four times a second. A widget cannot show that, and each
  // push rewrites a shared file, so only metadata changes and one-per-second
  // progress updates reach the native side.
  String? lastSignature;
  DateTime? lastSent;

  Future<void> push(PlayerState state) async {
    final snapshot = nowPlayingSnapshot(state);
    final signature = '${snapshot['title']}\u0000${snapshot['playing']}';
    final now = DateTime.now();
    final changed = signature != lastSignature;
    final stale = lastSent == null ||
        now.difference(lastSent!) >= const Duration(seconds: 1);
    if (!changed && !stale) return;
    lastSignature = signature;
    lastSent = now;
    try {
      await channel.invokeMethod<void>('update', snapshot);
    } on MissingPluginException {
      // A host without the native bridge (tests, an old build) must not break
      // playback.
    } on PlatformException {
      // The surface went away mid-push; the next update will recreate it.
    }
  }

  ref.listen<PlayerState>(
    playerControllerProvider,
    (_, next) => unawaited(push(next)),
    fireImmediately: true,
  );
});
