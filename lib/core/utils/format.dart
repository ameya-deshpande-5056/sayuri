import 'package:intl/intl.dart';

/// Formats a [Duration] as `m:ss` or `h:mm:ss`.
String formatDuration(Duration? duration, {bool showHours = true}) {
  if (duration == null || duration <= Duration.zero) return '0:00';
  final total = duration.inMilliseconds;
  final seconds = (total ~/ 1000) % 60;
  final minutes = (total ~/ 60000) % 60;
  final hours = total ~/ 3600000;
  if (hours > 0 && showHours) {
    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  final totalMinutes = total ~/ 60000;
  return '$totalMinutes:${seconds.toString().padLeft(2, '0')}';
}

/// Human friendly total, e.g. `3 hr 12 min`.
String formatTotalDuration(Duration? duration) {
  if (duration == null || duration <= Duration.zero) return '0 min';
  final hours = duration.inHours;
  final minutes = duration.inMinutes % 60;
  if (hours > 0) {
    return minutes == 0 ? '$hours hr' : '$hours hr $minutes min';
  }
  if (minutes == 0) {
    final seconds = duration.inSeconds;
    return '$seconds sec';
  }
  return '$minutes min';
}

/// Compact counts, e.g. `1.2k`, `3.4M`.
String formatCount(int value) {
  if (value < 1000) return '$value';
  if (value < 1000000) {
    final k = value / 1000;
    return '${_trim(k)}k';
  }
  final m = value / 1000000;
  return '${_trim(m)}M';
}

String _trim(double value) {
  final text = value < 10 ? value.toStringAsFixed(1) : value.toStringAsFixed(0);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}

/// Pluralising helper: `1 song` / `4 songs`.
String plural(int count, String singular, [String? pluralForm]) {
  if (count == 1) return '$count $singular';
  return '$count ${pluralForm ?? '${singular}s'}';
}

/// Short relative date, e.g. `Today`, `Yesterday`, `3 days ago`, `Mar 2024`.
String formatRelativeDate(DateTime? date, {DateTime? now}) {
  if (date == null) return '';
  final reference = now ?? DateTime.now();
  final local = date.toLocal();
  final startOfDay = DateTime(reference.year, reference.month, reference.day);
  final day = DateTime(local.year, local.month, local.day);
  final diff = startOfDay.difference(day).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff > 1 && diff < 7) return '$diff days ago';
  if (diff < 0) return DateFormat.yMMMd().format(local);
  if (local.year == reference.year) return DateFormat.MMMd().format(local);
  return DateFormat.yMMMd().format(local);
}

/// Compact file size, e.g. `4.2 MB`.
String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '—';
  const units = ['B', 'KB', 'MB', 'GB'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  return '${value.toStringAsFixed(value >= 10 ? 0 : 1)} ${units[unit]}';
}
