import 'dart:async';
import 'dart:io';
import 'package:permission_handler/permission_handler.dart' hide openAppSettings;
import 'package:permission_handler/permission_handler.dart' as ph
    show openAppSettings;

/// Service for handling runtime permissions on Android.
/// Requests and tracks: READ_MEDIA_AUDIO, READ_EXTERNAL_STORAGE, POST_NOTIFICATIONS, BLUETOOTH_CONNECT.
class PermissionService {
  PermissionService._();

  /// Requests all required runtime permissions.
  /// Returns a map of permission statuses keyed by permission name.
  static Future<Map<Permission, PermissionStatus>> requestAll() async {
    final results = <Permission, PermissionStatus>{};

    // READ_MEDIA_AUDIO is needed on Android 13+ for media store access
    if (Platform.isAndroid) {
      results[Permission.audio] = await Permission.audio.request();
      results[Permission.storage] = await Permission.storage.request();
    }

    // POST_NOTIFICATIONS is needed on Android 13+ for media notifications
    results[Permission.notification] = await Permission.notification.request();

    // BLUETOOTH_CONNECT is needed for Bluetooth playback controls on Android 12+
    results[Permission.bluetoothConnect] = await Permission.bluetoothConnect.request();
    results[Permission.bluetoothScan] = await Permission.bluetoothScan.request();

    return results;
  }

  /// Checks if all required permissions are granted.
  static Future<bool> areAllGranted() async {
    final results = await requestAll();
    return results.values.every((status) => status == PermissionStatus.granted);
  }

  /// Opens the app settings page so the user can grant permissions manually
  /// if they were previously denied with "Don't ask again".
  static Future<void> openAppSettings() async {
    await ph.openAppSettings();
  }

  /// Checks a single permission status.
  static Future<PermissionStatus> check(Permission permission) async {
    return permission.status;
  }
}