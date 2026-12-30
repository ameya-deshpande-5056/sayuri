import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/playback_channel.dart';

/// The Android bridge contract, exercised with a mocked method channel so the
/// consent and payload routing is asserted without a device (G18/G28/G30/G39).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.sayuri/playback');
  const bridge = PlaybackChannel(channel, true);
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'deleteMediaFile':
          return true;
        case 'queryPlaylists':
          return [
            {'name': 'Road trip', 'members': ['/music/A.mp3']},
          ];
        case 'isWifiConnected':
          return false;
        case 'mediaStoreArtwork':
          return '/cache/album.jpg';
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('deleteMediaFile sends the path and forwards the answer', () async {
    expect(await bridge.deleteMediaFile('/music/A.mp3'), isTrue);
    expect(calls.single.method, 'deleteMediaFile');
    expect(calls.single.arguments, {'path': '/music/A.mp3'});
  });

  test('a refused delete consent is false, not a fallback delete', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'consent_denied');
    });
    expect(await bridge.deleteMediaFile('/music/A.mp3'), isFalse);
  });

  test('queryPlaylists returns the native entries', () async {
    final entries = await bridge.queryPlaylists();
    expect(entries, hasLength(1));
    expect(entries!.single['name'], 'Road trip');
    expect(calls.single.method, 'queryPlaylists');
  });

  test('isWifiConnected forwards the connectivity answer', () async {
    expect(await bridge.isWifiConnected(), isFalse);
    expect(calls.single.method, 'isWifiConnected');
  });

  test('mediaStoreArtwork returns the cached cover path', () async {
    expect(await bridge.mediaStoreArtworkPath('/music/A.mp3'), '/cache/album.jpg');
    expect(calls.single.arguments, {'path': '/music/A.mp3'});
  });

  test('displayOptions sends exactly the show/blur flags', () async {
    await bridge.pushDisplayOptions(showArtwork: false, blurArtwork: true);
    expect(calls.single.method, 'displayOptions');
    expect(calls.single.arguments, {'showArtwork': false, 'blurArtwork': true});
    expect(
      displayOptionsPayload(showArtwork: false, blurArtwork: true),
      {'showArtwork': false, 'blurArtwork': true},
    );
  });

  test('on a non-Android host every hardware call is a safe no-op', () async {
    const desk = PlaybackChannel(channel, false);
    expect(await desk.deleteMediaFile('/music/A.mp3'), isNull);
    expect(await desk.queryPlaylists(), isNull);
    expect(await desk.isWifiConnected(), isTrue);
    expect(await desk.mediaStoreArtworkPath('/music/A.mp3'), isNull);
    await desk.pushDisplayOptions(showArtwork: true, blurArtwork: false);
    await desk.moveTaskToBack();
    expect(calls, isEmpty);
  });

  group('media-button routing (G30)', () {
    test('Oto media-button actions map to canonical transports', () {
      expect(canonicalTransportAction('toggle'), 'toggle');
      expect(canonicalTransportAction('next'), 'next');
      expect(canonicalTransportAction('skipToNext'), 'next');
      expect(canonicalTransportAction('previous'), 'previous');
      expect(canonicalTransportAction('skipToPrevious'), 'previous');
      expect(canonicalTransportAction('pause'), 'pause');
      expect(canonicalTransportAction('stop'), 'pause');
      expect(canonicalTransportAction('play'), 'play');
      expect(canonicalTransportAction('resume'), 'play');
      expect(canonicalTransportAction('headsetConnected'), 'headsetConnected');
      expect(canonicalTransportAction('audioBecomingNoisy'), 'audioBecomingNoisy');
      expect(canonicalTransportAction('audioFocusLost'), 'audioFocusLost');
      expect(
        canonicalTransportAction('audioFocusLostTransient'),
        'audioFocusLostTransient',
      );
      expect(canonicalTransportAction('audioFocusDuck'), 'audioFocusDuck');
      expect(canonicalTransportAction('audioFocusGain'), 'audioFocusGain');
    });

    test('unknown native actions are ignored instead of falling through', () {
      expect(canonicalTransportAction(''), isNull);
      expect(canonicalTransportAction('reverb'), isNull);
      expect(canonicalTransportAction('PLAY'), isNull);
    });
  });

  group('headset auto-play decision (G40)', () {
    test('resumes a loaded, paused track when the setting is on', () {
      expect(
        shouldAutoPlayOnHeadset(enabled: true, hasSong: true, playing: false),
        isTrue,
      );
    });

    test('never starts on its own or double-plays', () {
      expect(
        shouldAutoPlayOnHeadset(enabled: true, hasSong: false, playing: false),
        isFalse,
      );
      expect(
        shouldAutoPlayOnHeadset(enabled: true, hasSong: true, playing: true),
        isFalse,
      );
      expect(
        shouldAutoPlayOnHeadset(enabled: false, hasSong: true, playing: false),
        isFalse,
      );
    });
  });
}
