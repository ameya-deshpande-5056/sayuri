import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:sayuri/features/library/data/artwork_cache.dart';

/// Noise does not compress, so this stands in for full-resolution cover art;
/// a flat fill would come out a few kilobytes and prove nothing.
Uint8List noiseJpeg(int width, int height) {
  final image = img.Image(width: width, height: height);
  var seed = 12345;
  for (final pixel in image) {
    seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF;
    pixel
      ..r = seed & 0xFF
      ..g = (seed >> 8) & 0xFF
      ..b = (seed >> 16) & 0xFF;
  }
  return img.encodeJpg(image, quality: 95);
}

void main() {
  test('a cover inside the cap is returned exactly as embedded', () async {
    final small = img.encodePng(img.Image(width: 64, height: 64));
    final fitted = await fitArtworkForCache(small, mime: 'image/png');
    // Identity, not just equality: no decode, no recompress, no worker.
    expect(fitted, same(small));
  });

  test('an oversized cover is resized to the cap', () async {
    final original = noiseJpeg(1200, 1200);
    final fitted = await fitArtworkForCache(original, mime: 'image/jpeg');
    expect(fitted.length, lessThan(original.length));
    final decoded = img.decodeImage(fitted)!;
    expect(decoded.width, artworkMaxDimension);
    expect(decoded.height, artworkMaxDimension);
  });

  test('a non-square cover keeps its aspect ratio', () async {
    final original = noiseJpeg(1600, 800);
    final fitted = await fitArtworkForCache(original, mime: 'image/jpeg');
    final decoded = img.decodeImage(fitted)!;
    expect(decoded.width, artworkMaxDimension);
    expect(decoded.height, artworkMaxDimension ~/ 2);
  });

  test('undecodable bytes are cached as they are', () async {
    final junk = Uint8List.fromList(List<int>.filled(64, 0x42));
    expect(await fitArtworkForCache(junk), same(junk));
  });
}
