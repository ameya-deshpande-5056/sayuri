import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart' as permission_handler;
import 'package:shared_preferences/shared_preferences.dart';

/// One-time permission onboarding for Android 13+.
///
/// Oto Music (G2, G4) asks for media and notification permissions on first run
/// and re-requests after a "Don't ask again" denial via the app settings. Sayuri
/// has `permission_handler` in the lockfile; this service closes that gap.
///
/// Desktop and tests skip the whole flow.
class PermissionRuntime {
  static const _onboardedKey = 'sayuri.permissions.onboarded';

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

  static Future<bool> get wantsMedia async {
    if (!Platform.isAndroid) return false;
    final status = await permission_handler.Permission.audio.status;
    return !status.isGranted;
  }

  static Future<bool> get wantsNotifications async {
    if (!Platform.isAndroid) return false;
    final status = await permission_handler.Permission.notification.status;
    return !status.isGranted;
  }

  static Future<bool> requestMedia() async {
    if (!Platform.isAndroid) return true;
    final status = await permission_handler.Permission.audio.request();
    return status.isGranted;
  }

  static Future<bool> requestNotifications() async {
    if (!Platform.isAndroid) return true;
    final status = await permission_handler.Permission.notification.request();
    return status.isGranted;
  }

  static Future<bool> openAppSettings() async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    return permission_handler.openAppSettings();
  }
}
