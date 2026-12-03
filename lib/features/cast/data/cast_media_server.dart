import 'dart:io';

/// Serves the file being cast over the local network so a Chromecast can fetch it.
///
/// The Cast receiver cannot read the phone's storage, so this tiny HTTP server
/// exposes exactly one file with byte-range support, which the receiver needs to
/// seek. It binds to all interfaces on a random port and stops when casting ends.
class CastMediaServer {
  CastMediaServer(this.path);

  final String path;
  HttpServer? _server;
  String? _url;

  String? get url => _url;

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
    _url = 'http://$address:${server.port}/'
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
    final file = File(path);
    if (!await file.exists()) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    final length = await file.length();
    final range = request.headers.value(HttpHeaders.rangeHeader);
    var start = 0;
    var end = length - 1;
    if (range != null && range.startsWith('bytes=')) {
      final parts = range.substring(6).split('-');
      start = int.tryParse(parts.first) ?? 0;
      if (parts.length > 1 && parts[1].isNotEmpty) {
        end = int.tryParse(parts[1]) ?? end;
      }
      end = end.clamp(start, length - 1);
    }
    final response = request.response;
    response.headers.set(HttpHeaders.contentTypeHeader, contentType(path));
    response.headers.set(HttpHeaders.acceptRangesHeader, 'bytes');
    response.statusCode = range == null ? HttpStatus.ok : HttpStatus.partialContent;
    if (range != null) {
      response.headers.set(
        HttpHeaders.contentRangeHeader,
        'bytes $start-$end/$length',
      );
    }
    response.contentLength = end - start + 1;
    await response.addStream(file.openRead(start, end + 1));
    await response.close();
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
