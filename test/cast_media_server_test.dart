import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/cast/data/cast_media_server.dart';

void main() {
  late Directory tempDir;
  late File sampleFile;
  late CastMediaServer server;
  late Uri baseUri;
  late HttpClient client;

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('sayuri_cast_test');
    sampleFile = File('${tempDir.path}/track.mp3')
      ..writeAsBytesSync(utf8.encode('0123456789ABCDEF'));
    server = CastMediaServer(sampleFile.path);
    baseUri = Uri.parse(await server.start());
    client = HttpClient();
  });

  tearDown(() async {
    client.close(force: true);
    await server.stop();
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('serves full file with tokenized URL and audio headers', () async {
    final req = await client.getUrl(baseUri);
    final res = await req.close();
    final body = await utf8.decodeStream(res);

    expect(res.statusCode, HttpStatus.ok);
    expect(res.headers.value(HttpHeaders.contentTypeHeader), 'audio/mpeg');
    expect(res.headers.value(HttpHeaders.acceptRangesHeader), 'bytes');
    expect(body, '0123456789ABCDEF');
    // URL must contain a non-empty random session token segment before filename.
    expect(baseUri.pathSegments.length, 2);
    expect(baseUri.pathSegments.first.length, greaterThanOrEqualTo(16));
  });

  test('serves valid partial, open-ended, and suffix byte ranges', () async {
    // Explicit range
    var req = await client.getUrl(baseUri);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-4');
    var res = await req.close();
    expect(res.statusCode, HttpStatus.partialContent);
    expect(res.headers.value(HttpHeaders.contentRangeHeader), 'bytes 0-4/16');
    expect(await utf8.decodeStream(res), '01234');

    // Open-ended range
    req = await client.getUrl(baseUri);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=10-');
    res = await req.close();
    expect(res.statusCode, HttpStatus.partialContent);
    expect(res.headers.value(HttpHeaders.contentRangeHeader), 'bytes 10-15/16');
    expect(await utf8.decodeStream(res), 'ABCDEF');

    // Suffix range
    req = await client.getUrl(baseUri);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=-4');
    res = await req.close();
    expect(res.statusCode, HttpStatus.partialContent);
    expect(res.headers.value(HttpHeaders.contentRangeHeader), 'bytes 12-15/16');
    expect(await utf8.decodeStream(res), 'CDEF');
  });

  test('returns 416 for out-of-range or inverted byte ranges', () async {
    for (final range in ['bytes=999-1005', 'bytes=10-5', 'bytes=-0']) {
      final req = await client.getUrl(baseUri);
      req.headers.set(HttpHeaders.rangeHeader, range);
      final res = await req.close();
      await res.drain<void>();
      expect(res.statusCode, HttpStatus.requestedRangeNotSatisfiable);
      expect(res.headers.value(HttpHeaders.contentRangeHeader), 'bytes */16');
    }
  });

  test('returns 416 on empty file with Range header without hanging', () async {
    final emptyFile = File('${tempDir.path}/empty.mp3')..writeAsBytesSync([]);
    final emptyServer = CastMediaServer(emptyFile.path);
    final emptyUri = Uri.parse(await emptyServer.start());
    addTearDown(emptyServer.stop);

    final req = await client.getUrl(emptyUri);
    req.headers.set(HttpHeaders.rangeHeader, 'bytes=0-10');
    final res = await req.close().timeout(const Duration(seconds: 5));
    await res.drain<void>();

    expect(res.statusCode, HttpStatus.requestedRangeNotSatisfiable);
    expect(res.headers.value(HttpHeaders.contentRangeHeader), 'bytes */0');
  });

  test('returns 404 when session token is wrong or missing', () async {
    final badUri = baseUri.replace(path: '/wrongtoken/track.mp3');
    final req = await client.getUrl(badUri);
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, HttpStatus.notFound);
  });

  test('returns 404 when backing file was deleted', () async {
    sampleFile.deleteSync();
    final req = await client.getUrl(baseUri);
    final res = await req.close();
    await res.drain<void>();
    expect(res.statusCode, HttpStatus.notFound);
  });

  test('HEAD returns headers without body', () async {
    final req = await client.openUrl('HEAD', baseUri);
    final res = await req.close();
    final bytes = await res.fold<List<int>>([], (acc, b) => acc..addAll(b));

    expect(res.statusCode, HttpStatus.ok);
    expect(res.headers.value(HttpHeaders.contentTypeHeader), 'audio/mpeg');
    expect(res.contentLength, 16);
    expect(bytes, isEmpty);
  });
}
