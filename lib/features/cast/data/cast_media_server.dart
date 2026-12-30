import 'dart:io';
import 'dart:math';

/// Serves the file being cast over the local network so a Chromecast can fetch it.
///
/// The Cast receiver cannot read the phone's storage, so this tiny HTTP server
/// exposes exactly one file with byte-range support, which the receiver needs to
/// seek. It binds to all interfaces on a random port, guards the path with a
/// per-session random token, and stops when casting ends.
class CastMediaServer {
  CastMediaServer(this.path, {String? token})
      : _token = token ?? _generateToken();

  final String path;
  final String _token;
  HttpServer? _server;
  String? _url;

  String? get url => _url;

  String get _expectedPath =>
      '/$_token/${Uri.encodeComponent(File(path).uri.pathSegments.last)}';

  static String _generateToken() {
    final random = Random.secure();
    return List<String>.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  static const _contentTypes = {
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'mp4': 'audio/mp4',
    'aac': 'audio/aac',
    'flac': 'audio/flac',
    'ogg': 'audio/ogg',
    'oga': 'audio/ogg',
    'opus': 'audio/ogg',
    'wav': 'audio/wav',
    'wave': 'audio/wav',
    'webm': 'audio/webm',
  };

  static String contentType(String path) {
    final extension = path.split('.').last.toLowerCase();
    return _contentTypes[extension] ?? 'audio/mpeg';
  }

  Future<String> start() async {
    final file = File(path);
    final address = await _localAddress();
    final server = await HttpServer.bind(InternetAddress.anyIPv4, 0);
    _server = server;
    _url = 'http://$address:${server.port}/$_token/'
        '${Uri.encodeComponent(file.uri.pathSegments.last)}';
    server.listen(_serve);
    return _url!;
  }

  Future<void> stop() async {
    await _server?.close(force: true);
    _server = null;
    _url = null;
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      // Only serve the exact tokenized path for this cast session.
      if (request.uri.path != _expectedPath) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }

      final file = File(path);
      if (!await file.exists()) {
        response.statusCode = HttpStatus.notFound;
        await response.close();
        return;
      }

      final length = await file.length();
      final rangeHeader = request.headers.value(HttpHeaders.rangeHeader);
      var start = 0;
      var end = length - 1;
      var isPartial = false;

      if (rangeHeader != null) {
        final parsed = _parseByteRange(rangeHeader, length);
        if (parsed == null) {
          response.statusCode = HttpStatus.requestedRangeNotSatisfiable;
          response.headers.set(HttpHeaders.contentRangeHeader, 'bytes */$length');
          await response.close();
          return;
        }
        start = parsed.$1;
        end = parsed.$2;
        isPartial = true;
      }

      response.headers.set(HttpHeaders.contentTypeHeader, contentType(path));
      response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
      if (length == 0) {
        response.statusCode = HttpStatus.ok;
        response.contentLength = 0;
        await response.close();
        return;
      }

      response.statusCode =
          isPartial ? HttpStatus.partialContent : HttpStatus.ok;
      if (isPartial) {
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $start-$end/$length',
        );
      }
      response.contentLength = end - start + 1;
      if (request.method != 'HEAD') {
        await response.addStream(file.openRead(start, end + 1));
      }
      await response.close();
    } catch (_) {
      // Client disconnects or read errors must never crash the isolate or
      // leave an HTTP response hanging open.
      try {
        await response.close();
      } catch (_) {
        // Response already closed or socket aborted.
      }
    }
  }

  /// Parses a single HTTP byte range against [length].
  /// Returns `null` when the file is empty or the range is invalid/unsatisfiable.
  static (int, int)? _parseByteRange(String header, int length) {
    if (length <= 0 || !header.startsWith('bytes=')) return null;
    final spec = header.substring(6).split(',').first.trim();
    final dash = spec.indexOf('-');
    if (dash < 0) return null;

    final startText = spec.substring(0, dash).trim();
    final endText = spec.substring(dash + 1).trim();

    if (startText.isEmpty) {
      // Suffix range: bytes=-N
      final suffix = int.tryParse(endText);
      if (suffix == null || suffix <= 0) return null;
      final start = (length - suffix).clamp(0, length - 1);
      return (start, length - 1);
    }

    final start = int.tryParse(startText);
    if (start == null || start < 0 || start >= length) return null;

    if (endText.isEmpty) {
      return (start, length - 1);
    }

    final requestedEnd = int.tryParse(endText);
    if (requestedEnd == null || requestedEnd < start) return null;
    return (start, requestedEnd.clamp(start, length - 1));
  }

  static Future<String> _localAddress() async {
    for (final interface in await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    )) {
      for (final address in interface.addresses) {
        if (!address.isLoopback) return address.address;
      }
    }
    return '127.0.0.1';
  }
}
