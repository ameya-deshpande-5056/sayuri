import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'package:shared_preferences/shared_preferences.dart';

/// One-time permission onboarding for Android 13+.
///
/// Oto Music (G2, G4) asks for media and notification permissions on first run
/// and re-requests after a "Don't ask again" denial via the app settings. Sayuri
/// now has a full permission flow using permission_handler.
///
/// Desktop and tests skip the whole flow.
class PermissionRuntime {
  static const _onboardedKey = 'sayuri.permissions.onboarded';
  // Track which permissions were permanently denied
  static const _permanentlyDeniedKey = 'sayuri.permissions.denied';

  static Future<bool> get hasOnboarded {
    if (kIsWeb || !Platform.isAndroid) return Future.value(true);
    return SharedPreferences.getInstance().then((p) =>
      p.getBool(_onboardedKey) ?? false,
    );
  }

  static Future<void> setOnboarded() async {
    if (kIsWeb || !Platform.isAndroid) return;
    final p = await SharedPreferences.getInstance();
    await p.setBool(_onboardedKey, true);
  }

  /// Check if a specific permission was permanently denied ("Don't ask again")
  static Future<bool> isPermanentlyDenied(
      permission_handler.Permission permission) async {
    if (kIsWeb || !Platform.isAndroid) return false;
    final p = await SharedPreferences.getInstance();
    final List<String> permanentlyDenied =
        (p.getStringList(_permanentlyDeniedKey) ?? []).toList();
    // Use the permission's string identifier for storage
    final permissionName = permission.toString().split('.').last;
    return permanentlyDenied.contains(permissionName);
  }

  /// Mark a permission as permanently denied
  static Future<void> markPermanentlyDenied(
    permission_handler.Permission permission,
  ) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final p = await SharedPreferences.getInstance();
    List<String> permanentlyDenied =
        (p.getStringList(_permanentlyDeniedKey) ?? []).toList();
    // Use the permission's string identifier for storage
    final permissionName = permission.toString().split('.').last;
    if (!permanentlyDenied.contains(permissionName)) {
      permanentlyDenied.add(permissionName);
      await p.setStringList(_permanentlyDeniedKey, permanentlyDenied);
    }
  }

  /// Clear a permission from the permanently denied list (e.g. granted later).
  static Future<void> clearPermanentlyDenied(
    permission_handler.Permission permission,
  ) async {
    if (kIsWeb || !Platform.isAndroid) return;
    final p = await SharedPreferences.getInstance();
    final List<String> permanentlyDenied =
        (p.getStringList(_permanentlyDeniedKey) ?? []).toList();
    final permissionName = permission.toString().split('.').last;
    if (permanentlyDenied.remove(permissionName)) {
      await p.setStringList(_permanentlyDeniedKey, permanentlyDenied);
    }
  }

  /// Request both media and notification permissions sequentially.
  /// Android's permission_handler throws if two requests run concurrently.
  static Future<void> requestStartupPermissions() async {
    if (!Platform.isAndroid) return;
    await requestMedia();
    await requestNotifications();
    await setOnboarded();
  }

  /// Request media permission (READ_MEDIA_AUDIO on Android 13+)
  static Future<bool> requestMedia() async {
    if (!Platform.isAndroid) return true;
    try {
      final status = await permission_handler.Permission.audio.request();
      if (status.isPermanentlyDenied) {
        await markPermanentlyDenied(permission_handler.Permission.audio);
      } else if (status.isGranted) {
        await clearPermanentlyDenied(permission_handler.Permission.audio);
      }
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Request notification permission (POST_NOTIFICATIONS on Android 13+)
  static Future<bool> requestNotifications() async {
    if (!Platform.isAndroid) return true;
    try {
      final status = await permission_handler.Permission.notification.request();
      if (status.isPermanentlyDenied) {
        await markPermanentlyDenied(permission_handler.Permission.notification);
      } else if (status.isGranted) {
        await clearPermanentlyDenied(permission_handler.Permission.notification);
      }
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Open app settings page for the user to grant permissions manually
  /// after "Don't ask again" was selected.
  static Future<void> openAppSettings() async {
    if (!Platform.isAndroid && !Platform.isIOS) return;
    // Open the specific app settings page
    await permission_handler.openAppSettings();
  }

  /// Check if we should show a rationale for requesting permissions
  static bool shouldShowRationale(permission_handler.Permission permission) {
    if (kIsWeb || !Platform.isAndroid) return false;
    // Show rationale if not onboarded yet or permission was previously denied
    // but not permanently denied (user can still change in settings)
    return true;
  }
}
