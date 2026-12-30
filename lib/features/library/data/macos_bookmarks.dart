import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';

/// Persists and restores macOS app-scoped security bookmarks across restarts
/// via the native `com.sayuri/macos-bookmarks` method channel.
///
/// On non-macOS hosts (and when the native handler is absent in tests) every
/// call is a safe no-op.
class MacosBookmarks {
  const MacosBookmarks([
    this.channel = const MethodChannel('com.sayuri/macos-bookmarks'),
    this.macOS,
  ]);

  final MethodChannel channel;

  /// Overrides `Platform.isMacOS` for unit testing on other host OSes.
  final bool? macOS;

  bool get _isMacOS => macOS ?? Platform.isMacOS;

  static const MacosBookmarks instance = MacosBookmarks();

  Future<bool> saveBookmark(String path) async {
    if (!_isMacOS || path.isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>(
            'saveBookmark',
            {'path': path},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<String>> restoreBookmarks() async {
    if (!_isMacOS) return const [];
    try {
      final result = await channel.invokeListMethod<String>('restoreBookmarks');
      return result ?? const [];
    } on MissingPluginException {
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  Future<bool> removeBookmark(String path) async {
    if (!_isMacOS || path.isEmpty) return false;
    try {
      return await channel.invokeMethod<bool>(
            'removeBookmark',
            {'path': path},
          ) ??
          false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Automatically persists and cleans up macOS security-scoped bookmarks
/// whenever [AppSettings.scanFolders] changes.
final macosBookmarkSyncProvider = Provider<void>((ref) {
  ref.listen<List<String>>(
    settingsProvider.select((s) => s.scanFolders),
    (previous, next) {
      if (!Platform.isMacOS) return;
      final prevSet = (previous ?? const <String>[]).toSet();
      final nextSet = next.toSet();
      for (final added in nextSet.difference(prevSet)) {
        unawaited(MacosBookmarks.instance.saveBookmark(added));
      }
      for (final removed in prevSet.difference(nextSet)) {
        unawaited(MacosBookmarks.instance.removeBookmark(removed));
      }
    },
  );
});
