import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Path of the pubspec bundled as an asset so the version can be read at
/// runtime instead of being duplicated as a string literal.
const String appVersionAsset = 'pubspec.yaml';

/// Fallback used when the asset cannot be read (e.g. in unit tests that do
/// not load the asset bundle). Keep in sync with pubspec.yaml on a bump.
const String appVersionFallback = '0.0.6';

/// Strips any `+build` suffix from a pubspec version string so the UI only
/// displays the semantic app version (e.g. `0.0.2+2` -> `0.0.2`).
String formatAppVersion(String raw) {
  final plusIndex = raw.indexOf('+');
  return (plusIndex >= 0 ? raw.substring(0, plusIndex) : raw).trim();
}

/// Reads the `version:` line from the bundled pubspec.yaml without build metadata.
Future<String> loadAppVersion() async {
  try {
    final raw = await rootBundle.loadString(appVersionAsset);
    for (final rawLine in raw.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('version:')) {
        final value = formatAppVersion(line.substring('version:'.length).trim());
        if (value.isNotEmpty) return value;
      }
    }
  } catch (_) {
    // Fall through to the fallback below.
  }
  return appVersionFallback;
}

/// Riverpod provider exposing the loaded app version.
final appVersionProvider = FutureProvider<String>((ref) => loadAppVersion());
