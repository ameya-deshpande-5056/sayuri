import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Longest side, in pixels, a cached cover is allowed to keep.
///
/// A phone shows album art at a few hundred pixels (the player sheet, the
/// notification and the home-screen widgets), so print-resolution artwork
/// embedded at 1200-3000 px only wastes app data.
const artworkMaxDimension = 640;

/// Quality used when an oversized cover is re-encoded as JPEG.
const _jpegQuality = 82;

/// Cache key for one embedded cover, derived from the image bytes.
///
/// The key is content-addressed on purpose: every track of an album embeds the
/// same cover, and a path-keyed cache wrote one full-size copy per track, which
/// pushed app data into the hundreds of megabytes on a large library. The
/// digest is a 64-bit FNV-1a, which is stable across runs and platforms (unlike
/// `Object.hash`, which is seeded per isolate), so a rescan after a restart
/// reuses the same file instead of writing a new copy.
String artworkCacheKey(Uint8List bytes) {
  var hash = 0xcbf29ce484222325;
  for (final byte in bytes) {
    hash = (hash ^ byte) * 0x100000001b3;
  }
  // Keep the rendered name positive: a negative int would put a '-' in the
  // file name and collide with the length separator.
  final positive = hash & 0x7FFFFFFFFFFFFFFF;
  return '${positive.toRadixString(16).padLeft(16, '0')}-${bytes.length}';
}

bool _isPng(Uint8List bytes, String? mime) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47) {
    return true;
  }
  return mime?.toLowerCase().contains('png') ?? false;
}

/// The file name a cached cover gets for [bytes].
///
/// It carries the pixel cap as well as the content digest, so a rescan can
/// reuse the cached file without decoding it and a later change to
/// [artworkMaxDimension] produces new names instead of keeping old sizes.
String artworkCacheFileName(Uint8List bytes, {String? mime}) {
  final extension = _isPng(bytes, mime) ? 'png' : 'jpg';
  return '${artworkCacheKey(bytes)}-$artworkMaxDimension.$extension';
}

/// Whether [bytes] declares a canvas longer than [artworkMaxDimension].
///
/// Reads only the header (`startDecode`), so the common small cover costs a
/// few microseconds on the UI isolate and never spawns a worker.
bool _isOversized(Uint8List bytes) {
  try {
    final decoder = img.findDecoderForData(bytes);
    // No decoder, or a corrupt header: nothing could be resized, so there is
    // no point in spawning a worker and copying the bytes through it.
    if (decoder == null) return false;
    final info = decoder.startDecode(bytes);
    if (info == null) return false;
    final longest = info.width >= info.height ? info.width : info.height;
    return longest > artworkMaxDimension;
  } catch (_) {
    return false;
  }
}

/// Returns the bytes to store for one embedded cover, resizing off the UI
/// isolate when needed.
///
/// Covers arrive at whatever resolution the tagger used, often 1200-3000 px and
/// several hundred kilobytes each; a library of distinct albums multiplied that
/// into app data nobody asked for. Anything with a side longer than
/// [artworkMaxDimension] is resized and re-encoded. Covers already inside the
/// cap are returned untouched, so a sensible file is never recompressed and the
/// cache stays byte-identical for it.
///
/// The decode and resize are tens of milliseconds of CPU each, which on the UI
/// isolate is dropped frames while the scan walks a large library, so the work
/// runs on a short-lived background isolate. The header check above keeps the
/// spawn out of the common case, and a scan only pays for it once per distinct
/// cover (an existing cache file is reused without decoding at all).
Future<Uint8List> fitArtworkForCache(Uint8List bytes, {String? mime}) async {
  if (!_isOversized(bytes)) return bytes;
  try {
    return await Isolate.run(() => _resizeArtwork(bytes, mime: mime));
  } catch (_) {
    // A cover that cannot be decoded, or a host that cannot spawn an isolate,
    // still has usable art: keep the embedded bytes rather than dropping it.
    return bytes;
  }
}

/// The CPU-bound half of [fitArtworkForCache], run on a background isolate.
Uint8List _resizeArtwork(Uint8List bytes, {String? mime}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return bytes;
  final longest =
      decoded.width >= decoded.height ? decoded.width : decoded.height;
  if (longest <= artworkMaxDimension) return bytes;
  final scale = artworkMaxDimension / longest;
  final width = (decoded.width * scale).round().clamp(1, artworkMaxDimension);
  final height = (decoded.height * scale).round().clamp(1, artworkMaxDimension);
  final resized = img.copyResize(
    decoded,
    width: width,
    height: height,
    interpolation: img.Interpolation.average,
  );
  final encoded = _isPng(bytes, mime)
      ? img.encodePng(resized)
      : img.encodeJpg(resized, quality: _jpegQuality);
  // Never make a cover bigger than the file embeds: the rare image that
  // recompresses poorly is cheaper kept as it is.
  return encoded.length < bytes.length ? encoded : bytes;
}
