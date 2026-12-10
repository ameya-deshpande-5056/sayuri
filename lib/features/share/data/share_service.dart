import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/models/models.dart';

/// The platform hand-off, injectable so tests never open a share sheet.
typedef ShareLauncher = Future<void> Function(ShareParams params);

final shareLauncherProvider = Provider<ShareLauncher>((ref) {
  return (params) async {
    await SharePlus.instance.share(params);
  };
});

/// Shares the things Oto lets the user hand to another app: a song file, a
/// playlist as a file, or plain text (lyrics, tags).
class ShareService {
  const ShareService(this._launch);

  final ShareLauncher _launch;

  Future<void> songFile(Song song) {
    return _launch(ShareParams(
      files: [XFile(song.path, mimeType: 'audio/*')],
      text: '${song.title} — ${song.displayArtist}',
      subject: song.title,
    ));
  }

  Future<void> songFiles(List<Song> songs, {String? subject}) {
    if (songs.isEmpty) return Future.value();
    if (songs.length == 1) return songFile(songs.first);
    return _launch(ShareParams(
      files: [for (final s in songs) XFile(s.path, mimeType: 'audio/*')],
      subject: subject,
    ));
  }

  Future<void> playlistFile({
    required String name,
    required String contents,
    String extension = 'm3u8',
    String mimeType = 'audio/x-mpegurl',
  }) async {
    final directory = await Directory.systemTemp.createTemp('sayuri-share');
    final safeName = name.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final file = File('${directory.path}/$safeName.$extension');
    await file.writeAsString(contents);
    await _launch(ShareParams(
      files: [XFile(file.path, mimeType: mimeType)],
      subject: name,
    ));
  }

  Future<void> text(String value, {String? subject}) {
    return _launch(ShareParams(text: value, subject: subject));
  }
}

final shareServiceProvider = Provider<ShareService>((ref) {
  return ShareService(ref.watch(shareLauncherProvider));
});
