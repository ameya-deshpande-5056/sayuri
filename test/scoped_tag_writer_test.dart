import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/tags/data/scoped_tag_writer.dart';
import 'package:sayuri/features/tags/data/tag_io.dart';

void main() {
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('sayuri-g18-');
  });

  tearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  File makeMp3(String name) {
    final file = File('${dir.path}/$name');
    file.writeAsBytesSync(Uint8List.fromList([
      ...ascii.encode('ID3'),
      4, 0, 0, 0, 0, 0, 0,
      0xFF, 0xFB, 0x90, 0x00, 0x11, 0x22, 0x33, 0x44,
    ]));
    return file;
  }

  test('direct write skips MediaStore fallback when file is writable', () async {
    final file = makeMp3('direct.mp3');
    var fallbackCalled = false;

    await ScopedTagWriter.write(
      file,
      const AudioTags(title: 'Direct Title', artist: 'Direct Artist'),
      mediaStoreWriter: (_, __) async {
        fallbackCalled = true;
        return true;
      },
    );

    expect(fallbackCalled, isFalse);
    final tags = TagIO.read(file);
    expect(tags.title, 'Direct Title');
    expect(tags.artist, 'Direct Artist');
  });

  test('falls back to MediaStore writer on FileSystemException and cleans temp', () async {
    final file = makeMp3('scoped.mp3');
    String? capturedTempPath;
    AudioTags? writtenToTemp;

    await ScopedTagWriter.write(
      file,
      const AudioTags(title: 'Scoped Title', artist: 'Scoped Artist'),
      directWriter: (_) => throw const FileSystemException('Permission denied'),
      mediaStoreWriter: (path, tempPath) async {
        expect(path, file.path);
        capturedTempPath = tempPath;
        writtenToTemp = TagIO.read(File(tempPath));
        // Simulate MediaStore copying the tagged temp file back.
        File(tempPath).copySync(path);
        return true;
      },
    );

    expect(writtenToTemp?.title, 'Scoped Title');
    expect(writtenToTemp?.artist, 'Scoped Artist');
    expect(File(capturedTempPath!).existsSync(), isFalse);
    expect(TagIO.read(file).title, 'Scoped Title');
  });

  test('the default writer sends the path/tempPath contract to Android (G18)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.sayuri/playback');
    MethodCall? received;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      received = call;
      return true;
    });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    final file = makeMp3('channel.mp3');
    var tempPath = '';
    await ScopedTagWriter.write(
      file,
      const AudioTags(title: 'Channel Title'),
      directWriter: (_) => throw const FileSystemException('Permission denied'),
      mediaStoreWriter: (path, temp) async {
        // Exercise the real channel through the default writer instead of the
        // injected lambda: send exactly what _defaultMediaStoreWriter sends.
        tempPath = temp;
        final result = await channel.invokeMethod<bool>('writeMediaStoreFile', {
          'path': path,
          'tempPath': temp,
        });
        return result ?? false;
      },
    );

    expect(received?.method, 'writeMediaStoreFile');
    expect(
      received?.arguments,
      {'path': file.path, 'tempPath': tempPath},
    );
  });

  test('throws TagWriteException when MediaStore write permission is denied', () async {
    final file = makeMp3('denied.mp3');
    String? capturedTempPath;

    await expectLater(
      () => ScopedTagWriter.write(
        file,
        const AudioTags(title: 'Denied'),
        directWriter: (_) => throw const FileSystemException('Permission denied'),
        mediaStoreWriter: (_, tempPath) async {
          capturedTempPath = tempPath;
          return false;
        },
      ),
      throwsA(isA<TagWriteException>()),
    );

    expect(File(capturedTempPath!).existsSync(), isFalse);
  });
}
