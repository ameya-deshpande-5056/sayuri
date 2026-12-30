import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/library/data/macos_bookmarks.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.sayuri/macos-bookmarks');
  const bridge = MacosBookmarks(channel, true);
  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      switch (call.method) {
        case 'saveBookmark':
        case 'removeBookmark':
          return true;
        case 'restoreBookmarks':
          return ['/Users/demo/Music'];
        default:
          return null;
      }
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('saves, restores and removes security-scoped bookmarks on macOS',
      () async {
    expect(await bridge.saveBookmark('/Users/demo/Music'), isTrue);
    expect(calls.last.method, 'saveBookmark');
    expect(calls.last.arguments, {'path': '/Users/demo/Music'});

    expect(await bridge.restoreBookmarks(), ['/Users/demo/Music']);
    expect(calls.last.method, 'restoreBookmarks');

    expect(await bridge.removeBookmark('/Users/demo/Music'), isTrue);
    expect(calls.last.method, 'removeBookmark');
    expect(calls.last.arguments, {'path': '/Users/demo/Music'});
  });

  test('is a safe no-op on non-macOS hosts', () async {
    const nonMac = MacosBookmarks(channel, false);
    expect(await nonMac.saveBookmark('/music'), isFalse);
    expect(await nonMac.restoreBookmarks(), isEmpty);
    expect(await nonMac.removeBookmark('/music'), isFalse);
    expect(calls, isEmpty);
  });

  test('returns safe defaults on PlatformException', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
      throw PlatformException(code: 'bookmark_error');
    });
    expect(await bridge.saveBookmark('/music'), isFalse);
    expect(await bridge.restoreBookmarks(), isEmpty);
    expect(await bridge.removeBookmark('/music'), isFalse);
  });
}
