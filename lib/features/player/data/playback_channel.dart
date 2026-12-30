import 'dart:io';

import 'package:flutter/services.dart';

/// The payload `PlaybackService` reads to decide whether the lock screen and
/// notification draw the cover, and whether it is blurred (G39).
Map<String, Object?> displayOptionsPayload({
  required bool showArtwork,
  required bool blurArtwork,
}) =>
    {'showArtwork': showArtwork, 'blurArtwork': blurArtwork};

/// Whether a `headsetConnected` event should resume playback (G40).
///
/// The decision is pure so the event path can be asserted without a headset:
/// the setting must be on, a track must already be loaded and nothing may be
/// playing (connecting a headset while paused resumes; connecting while
/// already playing does nothing).
bool shouldAutoPlayOnHeadset({
  required bool enabled,
  required bool hasSong,
  required bool playing,
}) =>
    enabled && hasSong && !playing;

/// Canonical transport action for a native command (G30).
///
/// `PlaybackService`/`MediaButtonIntentReceiver` send Oto's media-button
/// actions (`toggle`, `next`, `previous`, `pause`, `stop`) plus the session
/// aliases; the mapping is pure so headset routing is asserted without a
/// device. Unknown actions return null and are ignored.
String? canonicalTransportAction(String action) => switch (action) {
      'play' || 'resume' => 'play',
      'pause' || 'stop' => 'pause',
      'toggle' => 'toggle',
      'next' || 'skipToNext' => 'next',
      'previous' || 'skipToPrevious' => 'previous',
      'seek' => 'seek',
      'favorite' => 'favorite',
      'headsetConnected' => 'headsetConnected',
      'audioBecomingNoisy' => 'audioBecomingNoisy',
      'audioFocusLost' => 'audioFocusLost',
      'audioFocusLostTransient' => 'audioFocusLostTransient',
      'audioFocusDuck' => 'audioFocusDuck',
      'audioFocusGain' => 'audioFocusGain',
      'playId' => 'playId',
      'handoff' => 'handoff',
      _ => null,
    };

/// Typed access to the `com.sayuri/playback` Android bridge.
///
/// Every native-only operation the library needs (scoped-storage delete
/// consent, MediaStore playlists and artwork, headphone state) goes through
/// here instead of ad-hoc `MethodChannel` calls, so the request/response
/// contract can be asserted with a mocked channel on a host without a device.
class PlaybackChannel {
  const PlaybackChannel(
    [this.channel = const MethodChannel('com.sayuri/playback'),
    this.android,
  ]);

  final MethodChannel channel;

  /// Overrides `Platform.isAndroid` so the channel contract can be tested on a
  /// desktop host; production leaves it null.
  final bool? android;

  bool get _isAndroid => android ?? Platform.isAndroid;

  static const PlaybackChannel instance = PlaybackChannel();

  /// Deletes a media file through MediaStore, asking for the system delete
  /// consent when scoped storage requires it. Null when the platform has no
  /// handler (desktop/tests), false when the user refused.
  Future<bool?> deleteMediaFile(String path) async {
    if (!_isAndroid) return null;
    try {
      return await channel.invokeMethod<bool>('deleteMediaFile', {'path': path});
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return false;
    }
  }

  /// Batch-deletes media files through MediaStore with a single system consent
  /// dialog on Android 11+. Returns null when the platform has no handler.
  Future<List<bool>?> deleteMediaFiles(List<String> paths) async {
    if (!_isAndroid) return null;
    try {
      final result = await channel.invokeMethod<List<Object?>>(
        'deleteMediaFiles',
        {'paths': paths},
      );
      if (result == null) return null;
      return [for (final item in result) item == true];
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return List<bool>.filled(paths.length, false);
    }
  }

  /// The device's MediaStore playlists as `{name, members: [paths]}`.
  Future<List<Map<dynamic, dynamic>>?> queryPlaylists() async {
    if (!_isAndroid) return null;
    try {
      return await channel.invokeListMethod<Map<dynamic, dynamic>>(
        'queryPlaylists',
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  /// True when the active network is Wi-Fi (or Ethernet on desktop), used by
  /// the `Only Wi-Fi` metadata-download mode.
  Future<bool> isWifiConnected() async {
    if (!_isAndroid) return true;
    try {
      return await channel.invokeMethod<bool>('isWifiConnected') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  /// A cached copy of the MediaStore album cover for [path], or null.
  Future<String?> mediaStoreArtworkPath(String path) async {
    if (!_isAndroid) return null;
    try {
      return await channel.invokeMethod<String>(
        'mediaStoreArtwork',
        {'path': path},
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  Future<void> pushDisplayOptions({
    required bool showArtwork,
    required bool blurArtwork,
  }) async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod<void>(
        'displayOptions',
        displayOptionsPayload(
          showArtwork: showArtwork,
          blurArtwork: blurArtwork,
        ),
      );
    } on MissingPluginException {
      // No native side (tests/desktop); the setting still persists.
    } on PlatformException {
      // A rejected option must not break playback.
    }
  }

  Future<void> moveTaskToBack() async {
    if (!_isAndroid) return;
    try {
      await channel.invokeMethod<void>('moveTaskToBack');
    } on MissingPluginException {
      // Tests.
    } on PlatformException {
      // Ignore.
    }
  }
}
