import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/external/presentation/external_player_page.dart';

class _FakeExternalBackend implements ExternalAudioBackend {
  final _posController = StreamController<Duration>.broadcast();
  final _playingController = StreamController<bool>.broadcast();
  Duration _position = Duration.zero;
  bool playing = false;
  int playCalls = 0;
  int pauseCalls = 0;
  final List<Duration> seeks = [];

  @override
  Future<Duration?> setFilePath(String path) async =>
      const Duration(seconds: 120);

  @override
  Future<void> play() async {
    playCalls++;
    playing = true;
    _playingController.add(true);
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    playing = false;
    _playingController.add(false);
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    seeks.add(position);
    _posController.add(position);
  }

  @override
  Duration get position => _position;

  @override
  Stream<Duration> get positionStream => _posController.stream;

  @override
  Stream<bool> get playingStream => _playingController.stream;

  @override
  Future<void> dispose() async {
    await _posController.close();
    await _playingController.close();
  }
}

void main() {
  late Directory tempDir;
  late File audioFile;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sayuri_ext_test_');
    audioFile = File('${tempDir.path}/sample.flac');
    await audioFile.writeAsBytes(List<int>.filled(64, 0));
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets('compact and expanded modes, skip, play/pause, and handoff',
      (tester) async {
    final backend = _FakeExternalBackend();
    final channelCalls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('com.sayuri/external_player'),
      (call) async {
        channelCalls.add(call);
        return true;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('com.sayuri/external_player'),
        null,
      );
    });

    await tester.pumpWidget(
      MaterialApp(
        home: ExternalPlayerPage(
          path: audioFile.path,
          title: 'Test Track',
          backendFactory: () => backend,
        ),
      ),
    );
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();

    expect(find.text('PLAYING FROM FILES'), findsOneWidget);
    expect(find.text('Test Track'), findsOneWidget);
    expect(find.text('Open in Sayuri'), findsOneWidget);
    expect(backend.playCalls, 1);

    // Toggle play -> pause.
    await tester.tap(find.byKey(const Key('external_play_pause')));
    await tester.pump();
    expect(backend.pauseCalls, 1);

    // Forward 10s, then back 10s.
    await tester.tap(find.byKey(const Key('external_fwd10')));
    await tester.pump();
    expect(backend.seeks.last, const Duration(seconds: 10));

    await tester.tap(find.byKey(const Key('external_back10')));
    await tester.pump();
    expect(backend.seeks.last, Duration.zero);

    // Expand card -> format chips appear.
    await tester.tap(find.byKey(const Key('external_expand_collapse')));
    await tester.pumpAndSettle();
    expect(find.text('FLAC'), findsOneWidget);

    // Open in Sayuri -> invokes handoff on MethodChannel.
    await tester.tap(find.byKey(const Key('external_open_in_app')));
    await tester.pump();
    expect(
      channelCalls.any((c) => c.method == 'openInSayuri'),
      isTrue,
    );

    // Close button -> invokes close on MethodChannel.
    await tester.tap(find.byKey(const Key('external_close')));
    await tester.pump();
    expect(channelCalls.any((c) => c.method == 'close'), isTrue);
  });
}
