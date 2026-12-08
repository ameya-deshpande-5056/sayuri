import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

/// The reporter injected in `main()` (tests override it with a temp folder).
final crashReporterProvider = Provider<CrashReporter>(
  (ref) => CrashReporter(
    Directory(p.join(Directory.systemTemp.path, 'sayuri-diagnostics')),
  ),
);

/// The previous run's report when it exited uncleanly, else null. Read once on
/// launch to offer the diagnostic prompt (G48).
final pendingCrashDiagnosticProvider = Provider<String?>((ref) => null);

/// One stored crash report.
class CrashReport {
  const CrashReport({
    required this.file,
    required this.source,
    required this.timestamp,
    required this.thread,
    this.description,
    this.trace = '',
    this.breadcrumbs = '',
  });

  final File file;
  final String source;
  final DateTime timestamp;
  final String thread;
  final String? description;
  final String trace;
  final String breadcrumbs;

  /// The copyable text, in Oto's `source=/timestamp=/thread=/…` layout.
  String toText() {
    final buffer = StringBuffer()
      ..writeln('source=$source')
      ..writeln('timestamp=${timestamp.millisecondsSinceEpoch}')
      ..writeln('time=${timestamp.toIso8601String()}')
      ..writeln('thread=$thread');
    if (description != null && description!.trim().isNotEmpty) {
      buffer.writeln('description=${description!.replaceAll('\n', ' ')}');
    }
    buffer
      ..writeln()
      ..writeln('---- trace ----')
      ..writeln(trace)
      ..writeln()
      ..writeln('---- breadcrumbs ----')
      ..writeln(breadcrumbs);
    return buffer.toString();
  }

  static CrashReport? fromFile(File file, String raw) {
    String? field(String name) {
      for (final line in raw.split('\n')) {
        if (line.startsWith('$name=')) return line.substring(name.length + 1);
      }
      return null;
    }

    final timestamp = int.tryParse(field('timestamp') ?? '') ??
        file.lastModifiedSync().millisecondsSinceEpoch;
    final traceAt = raw.indexOf('---- trace ----');
    final crumbsAt = raw.indexOf('---- breadcrumbs ----');
    return CrashReport(
      file: file,
      source: field('source') ?? 'DART',
      timestamp: DateTime.fromMillisecondsSinceEpoch(timestamp),
      thread: field('thread') ?? 'main',
      description: field('description'),
      trace: traceAt < 0
          ? raw
          : raw.substring(
              traceAt + '---- trace ----'.length,
              crumbsAt < 0 ? raw.length : crumbsAt,
            ).trim(),
      breadcrumbs: crumbsAt < 0
          ? ''
          : raw.substring(crumbsAt + '---- breadcrumbs ----'.length).trim(),
    );
  }
}

/// Detects an unclean shutdown and keeps the last crash reports (G48).
///
/// Matches Oto's `crash_logs` store: one file per crash under a `crash_logs`
/// directory, each with `source`, `timestamp`, app version, thread,
/// description, a trace and breadcrumbs, keeping only the ten newest. A session
/// marker distinguishes a crash from a normal exit; the next launch offers the
/// newest report instead of losing the failure silently.
class CrashReporter {
  CrashReporter(this.directory, {this.maxReports = 10});

  final Directory directory;
  final int maxReports;

  final List<String> _breadcrumbs = [];

  File get _sessionFile => File(p.join(directory.path, 'session.lock'));
  Directory get _logDirectory =>
      Directory(p.join(directory.path, 'crash_logs'));

  Future<void> _ensureDirectory() async {
    if (!await _logDirectory.exists()) {
      await _logDirectory.create(recursive: true);
    }
  }

  /// A short trail of what the app was doing, appended to the next report.
  void addBreadcrumb(String message) {
    _breadcrumbs.add(message);
    if (_breadcrumbs.length > 30) _breadcrumbs.removeAt(0);
  }

  Future<bool> hadUncleanExit() async {
    try {
      return await _sessionFile.exists();
    } catch (_) {
      return false;
    }
  }

  Future<void> markSessionStart({String? appVersion}) async {
    await _ensureDirectory();
    await _sessionFile.writeAsString(
      '${DateTime.now().toIso8601String()}\n${appVersion ?? ''}',
      flush: true,
    );
  }

  Future<void> markCleanExit() async {
    try {
      if (await _sessionFile.exists()) await _sessionFile.delete();
    } catch (_) {
      // A failed marker cleanup must not block quitting.
    }
  }

  /// Every stored report, newest first.
  Future<List<CrashReport>> reports() async {
    try {
      if (!await _logDirectory.exists()) return const [];
      final files = _logDirectory
          .listSync()
          .whereType<File>()
          .where((file) => p.basename(file.path).startsWith('crash_'))
          .toList();
      final reports = <CrashReport>[];
      for (final file in files) {
        try {
          final report = CrashReport.fromFile(file, file.readAsStringSync());
          if (report != null) reports.add(report);
        } catch (_) {
          // A half-written file is ignored.
        }
      }
      reports.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return reports;
    } catch (_) {
      return const [];
    }
  }

  Future<CrashReport?> latestReport() async {
    final all = await reports();
    return all.isEmpty ? null : all.first;
  }

  /// The newest report as copyable text, or null when there is none.
  Future<String?> previousCrashReport() async =>
      (await latestReport())?.toText();

  Future<void> recordCrash(
    Object error,
    StackTrace? stack, {
    String source = 'DART',
    String thread = 'main',
    String? context,
  }) async {
    try {
      await _ensureDirectory();
      final timestamp = DateTime.now();
      final description = context ?? '$error';
      final seed =
          timestamp.millisecondsSinceEpoch.hashCode ^ source.hashCode;
      final suffix = seed.toRadixString(16).padLeft(8, '0');
      final suffix8 =
          suffix.substring(suffix.length - 8 > 0 ? suffix.length - 8 : 0);
      final file = File(
        p.join(
          _logDirectory.path,
          'crash_${timestamp.millisecondsSinceEpoch}_$suffix8.txt',
        ),
      );
      final buffer = StringBuffer()
        ..writeln('source=$source')
        ..writeln('timestamp=${timestamp.millisecondsSinceEpoch}')
        ..writeln('time=${timestamp.toIso8601String()}')
        ..writeln('thread=$thread')
        ..writeln('description=${description.replaceAll('\n', ' ')}')
        ..writeln()
        ..writeln('---- trace ----')
        ..writeln('$error')
        ..writeln(stack?.toString() ?? '')
        ..writeln()
        ..writeln('---- breadcrumbs ----')
        ..writeln(_breadcrumbs.join('\n'));
      await file.writeAsString(buffer.toString(), flush: true);
      await prune();
    } catch (_) {
      // Diagnostics are best effort.
    }
  }

  /// Keeps only the newest [maxReports] files (Oto keeps ten).
  Future<void> prune() async {
    try {
      if (!await _logDirectory.exists()) return;
      final files = _logDirectory
          .listSync()
          .whereType<File>()
          .where((file) => p.basename(file.path).startsWith('crash_'))
          .toList()
        ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));
      for (final file in files.skip(maxReports)) {
        try {
          file.deleteSync();
        } catch (_) {
          // Ignore.
        }
      }
    } catch (_) {
      // Ignore.
    }
  }

  Future<void> clearReport() => clearReports();

  Future<void> clearReports() async {
    try {
      if (!await _logDirectory.exists()) return;
      for (final file in _logDirectory.listSync().whereType<File>()) {
        try {
          file.deleteSync();
        } catch (_) {
          // Ignore.
        }
      }
    } catch (_) {
      // Ignore.
    }
  }
}
