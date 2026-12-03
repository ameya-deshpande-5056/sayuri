import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app_settings.dart';

/// Injected in `main()` once preferences have been loaded.
final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('sharedPreferencesProvider must be overridden'),
);

const _settingsKey = 'sayuri.settings.v1';

/// The preference key the settings snapshot is stored under, shared with the
/// background backup worker.
const settingsPreferenceKey = _settingsKey;

/// Owns the persisted [AppSettings] snapshot.
class SettingsController extends StateNotifier<AppSettings> {
  SettingsController(this._prefs)
      : super(_read(_prefs)) {
    _scheduleBackupMaintenance();
  }

  final SharedPreferences _prefs;

  /// Reads the persisted settings, used by the background backup worker.
  static AppSettings readFrom(SharedPreferences prefs) => _read(prefs);

  static AppSettings _read(SharedPreferences prefs) {
    final raw = prefs.getString(_settingsKey);
    if (raw == null) return AppSettings();
    try {
      return AppSettings.fromJson((jsonDecode(raw) as Map).cast<String, Object?>());
    } catch (_) {
      return AppSettings();
    }
  }

  void update(AppSettings Function(AppSettings current) transform) {
    state = transform(state);
    _persist();
  }

  void replace(AppSettings settings) {
    state = settings;
    _persist();
  }

  void reset() {
    state = AppSettings();
    _prefs.remove(_settingsKey);
  }

  void _persist() {
    _prefs.setString(_settingsKey, jsonEncode(state.toJson()));
  }

  void _scheduleBackupMaintenance() {
    // Backups are scheduled by the backup feature, which reads the interval
    // from these settings; nothing to do at construction time.
  }
}

final settingsProvider = StateNotifierProvider<SettingsController, AppSettings>(
  (ref) => SettingsController(ref.watch(sharedPreferencesProvider)),
);
