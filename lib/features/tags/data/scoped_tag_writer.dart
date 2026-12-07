import 'dart:io';

import 'package:flutter/services.dart';

import 'tag_io.dart';

typedef MediaStoreWriter = Future<bool> Function(String path, String tempPath);

/// Writes audio tags to [file], falling back to Android's MediaStore write
/// request when scoped storage rejects a direct file write (G18).
class ScopedTagWriter {
  const ScopedTagWriter._();

  static const MethodChannel _channel = MethodChannel('com.sayuri/playback');

  static Future<void> write(
    File file,
    AudioTags tags, {
    Uint8List? artwork,
    String? artworkMime,
    MediaStoreWriter? mediaStoreWriter,
    void Function(File target)? directWriter,
  }) async {
    final writeDirect = directWriter ??
        (target) => TagIO.write(
              target,
              tags,
              artwork: artwork,
              artworkMime: artworkMime,
            );

    try {
      writeDirect(file);
      return;
    } on FileSystemException {
      if (!Platform.isAndroid && mediaStoreWriter == null) rethrow;
    }

    final ext = file.path.contains('.') ? '.${file.path.split('.').last}' : '';
    final temp = File(
      '${Directory.systemTemp.path}/sayuri-scoped-${DateTime.now().microsecondsSinceEpoch}$ext',
    );
    try {
      await file.copy(temp.path);
      TagIO.write(
        temp,
        tags,
        artwork: artwork,
        artworkMime: artworkMime,
      );
      final writer = mediaStoreWriter ?? _defaultMediaStoreWriter;
      final ok = await writer(file.path, temp.path);
      if (!ok) {
        throw TagWriteException('Write permission was denied for ${file.path}');
      }
    } finally {
      if (temp.existsSync()) {
        try {
          temp.deleteSync();
        } catch (_) {}
      }
    }
  }

  static Future<bool> _defaultMediaStoreWriter(
    String path,
    String tempPath,
  ) async {
    final result = await _channel.invokeMethod<bool>('writeMediaStoreFile', {
      'path': path,
      'tempPath': tempPath,
    });
    return result ?? false;
  }
}
