import 'dart:async';
import 'dart:io';

import 'package:flutter_chrome_cast/cast_context.dart';
import 'package:flutter_chrome_cast/discovery.dart';
import 'package:flutter_chrome_cast/entities.dart';
import 'package:flutter_chrome_cast/enums.dart';
import 'package:flutter_chrome_cast/media.dart';
import 'package:flutter_chrome_cast/models.dart';
import 'package:flutter_chrome_cast/session.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../player/data/player_controller.dart';
import 'cast_media_server.dart';

/// The Chromecast state exposed to the UI.
/// Oto delegates reconnection to Cast's `ReconnectionService`; Sayuri makes
/// the same three attempts itself before handing playback back to the phone
/// (G28). The policy is pure so it can be asserted without a receiver.
const int castReconnectAttempts = 3;

Duration castReconnectDelay(int attempt) =>
    Duration(seconds: attempt * 2);

bool shouldReconnectCast(int attempts) => attempts < castReconnectAttempts;

class CastState {
  const CastState({
    this.devices = const [],
    this.connected,
    this.casting = false,
    this.remotePlaying = false,
    this.error,
  });

  final List<GoogleCastDevice> devices;
  final GoogleCastDevice? connected;
  final bool casting;
  final bool remotePlaying;
  final String? error;

  CastState copyWith({
    List<GoogleCastDevice>? devices,
    GoogleCastDevice? connected,
    bool clearConnected = false,
    bool? casting,
    bool? remotePlaying,
    String? error,
    bool clearError = false,
  }) =>
      CastState(
        devices: devices ?? this.devices,
        connected: clearConnected ? null : (connected ?? this.connected),
        casting: casting ?? this.casting,
        remotePlaying: remotePlaying ?? this.remotePlaying,
        error: clearError ? null : (error ?? this.error),
      );
}

/// Drives Chromecast: discovery, connecting, streaming the current file from the
/// local [CastMediaServer], and mirroring the remote player's state.
final castControllerProvider =
    StateNotifierProvider<CastController, CastState>(CastController.new);

class CastController extends StateNotifier<CastState> {
  CastController(this._ref) : super(const CastState()) {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    _initialize();
  }

  final Ref _ref;
  final List<StreamSubscription<Object?>> _subscriptions = [];
  CastMediaServer? _server;

  /// Reconnection state (G28): keep the last device so a dropped session can
  /// resume instead of dropping the user back to the phone.
  GoogleCastDevice? _lastDevice;
  int _reconnectAttempts = 0;
  bool _reconnecting = false;

  bool get isSupported => Platform.isAndroid || Platform.isIOS;

  Future<void> _initialize() async {
    try {
      final options = Platform.isAndroid
          ? GoogleCastOptionsAndroid(
              appId: GoogleCastDiscoveryCriteria.kDefaultApplicationId,
              stopCastingOnAppTerminated: true,
            )
          : GoogleCastOptions(
              stopCastingOnAppTerminated: true,
              suspendSessionsWhenBackgrounded: false,
            );
      await GoogleCastContext.instance.setSharedInstanceWithOptions(options);
      await GoogleCastDiscoveryManager.instance.startDiscovery();
      _subscriptions.add(
        GoogleCastDiscoveryManager.instance.devicesStream.listen((devices) {
          state = state.copyWith(devices: devices);
        }),
      );
      _subscriptions.add(
        GoogleCastSessionManager.instance.currentSessionStream.listen((session) {
          if (session == null) {
            _onSessionEnded();
          }
        }),
      );
      _subscriptions.add(
        GoogleCastRemoteMediaClient.instance.mediaStatusStream.listen((status) {
          if (status == null) return;
          state = state.copyWith(
            remotePlaying: status.playerState == CastMediaPlayerState.playing,
          );
        }),
      );
    } catch (error) {
      state = state.copyWith(error: '$error');
    }
  }

  Future<void> connect(GoogleCastDevice device) async {
    final connected =
        await GoogleCastSessionManager.instance.startSessionWithDevice(device);
    if (!connected) {
      state = state.copyWith(error: 'Could not connect to ${device.friendlyName}');
      return;
    }
    _lastDevice = device;
    _reconnectAttempts = 0;
    state = state.copyWith(connected: device, clearError: true);
    await castCurrent();
  }

  /// A dropped session first tries to rejoin the same receiver, then releases
  /// the cast state and hands playback back to the phone (G28).
  Future<void> _onSessionEnded() async {
    _server?.stop();
    _server = null;
    final device = _lastDevice;
    if (_reconnecting || device == null ||
        !shouldReconnectCast(_reconnectAttempts)) {
      _reconnecting = false;
      _lastDevice = null;
      state = state.copyWith(clearConnected: true, casting: false);
      return;
    }
    _reconnecting = true;
    _reconnectAttempts++;
    state = state.copyWith(
      error: 'Reconnecting to ${device.friendlyName}…',
      casting: false,
    );
    await Future<void>.delayed(castReconnectDelay(_reconnectAttempts));
    if (!mounted) return;
    var reconnected = false;
    try {
      reconnected = await GoogleCastSessionManager.instance
          .startSessionWithDevice(device);
    } catch (_) {
      reconnected = false;
    }
    _reconnecting = false;
    if (!mounted) return;
    if (!reconnected) {
      await _onSessionEnded();
      return;
    }
    _reconnectAttempts = 0;
    state = state.copyWith(connected: device, clearError: true);
    await castCurrent();
  }

  /// Casts the song that is playing (or the first queued song) to the receiver.
  Future<void> castCurrent() async {
    final player = _ref.read(playerControllerProvider);
    final song = player.current;
    if (song == null) return;
    await castSong(song);
  }

  Future<void> castSong(Song song) async {
    try {
      await _server?.stop();
      final server = CastMediaServer(song.path);
      final url = await server.start();
      _server = server;
      final controller = _ref.read(playerControllerProvider.notifier);
      final position = _ref.read(playerControllerProvider).position;
      await controller.pause();
      await GoogleCastRemoteMediaClient.instance.loadMedia(
        GoogleCastMediaInformation(
          contentId: url,
          contentUrl: Uri.parse(url),
          streamType: CastMediaStreamType.buffered,
          contentType: CastMediaServer.contentType(song.path),
          duration: song.duration,
          metadata: GoogleCastMusicMediaMetadata(
            title: song.title,
            artist: song.displayArtist,
            albumName: song.album,
          ),
        ),
        autoPlay: true,
        playPosition: position,
      );
      state = state.copyWith(casting: true, clearError: true);
    } catch (error) {
      state = state.copyWith(error: '$error');
    }
  }

  Future<void> toggle() async {
    if (!state.casting) return;
    if (state.remotePlaying) {
      await GoogleCastRemoteMediaClient.instance.pause();
    } else {
      await GoogleCastRemoteMediaClient.instance.play();
    }
  }

  Future<void> seek(Duration position) async {
    if (!state.casting) return;
    await GoogleCastRemoteMediaClient.instance.seek(
      GoogleCastMediaSeekOption(position: position),
    );
  }

  Future<void> disconnect() async {
    await _server?.stop();
    _server = null;
    _lastDevice = null;
    _reconnectAttempts = 0;
    await GoogleCastSessionManager.instance.endSessionAndStopCasting();
    state = state.copyWith(clearConnected: true, casting: false);
    // Hand playback back to the phone after the receiver is released.
    await _ref.read(playerControllerProvider.notifier).resume();
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _server?.stop();
    super.dispose();
  }
}
