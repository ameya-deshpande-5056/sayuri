import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/diagnostics/crash_reporter.dart';
import 'package:sayuri/core/settings/app_settings.dart';

void main() {
  late Directory directory;
  late CrashReporter reporter;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('sayuri-crash-test');
    reporter = CrashReporter(directory);
  });

  tearDown(() {
    if (directory.existsSync()) directory.deleteSync(recursive: true);
  });

  test('a session marker means the previous run did not exit cleanly',
      () async {
    expect(await reporter.hadUncleanExit(), isFalse);
    await reporter.markSessionStart(appVersion: '1.0.0');
    expect(await reporter.hadUncleanExit(), isTrue);

    await reporter.markCleanExit();
    expect(await reporter.hadUncleanExit(), isFalse);
  });

  test('a report keeps Oto fields, trace and breadcrumbs', () async {
    reporter.addBreadcrumb('opened library');
    await reporter.recordCrash(
      StateError('boom'),
      StackTrace.current,
      source: 'FLUTTER',
      context: 'FlutterError',
    );

    final report = await reporter.latestReport();
    expect(report, isNotNull);
    expect(report!.source, 'FLUTTER');
    expect(report.thread, 'main');
    expect(report.description, 'FlutterError');
    expect(report.trace, contains('boom'));
    expect(report.breadcrumbs, contains('opened library'));

    final text = await reporter.previousCrashReport();
    expect(text, contains('source=FLUTTER'));
    expect(text, contains('timestamp='));
    expect(text, contains('---- trace ----'));
    expect(text, contains('---- breadcrumbs ----'));
  });

  test('keeps only the ten newest reports', () async {
    for (var i = 0; i < 13; i++) {
      await reporter.recordCrash(StateError('crash $i'), null);
      // Distinct mtimes keep the retention order deterministic.
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    final reports = await reporter.reports();
    expect(reports, hasLength(10));
    expect(
      Directory('${directory.path}/crash_logs').listSync().length,
      10,
    );
  });

  test('clearing removes every stored report', () async {
    await reporter.recordCrash(StateError('boom'), null);
    expect(await reporter.latestReport(), isNotNull);
    await reporter.clearReports();
    expect(await reporter.latestReport(), isNull);
    expect(await reporter.previousCrashReport(), isNull);
  });

  test('crash reporting is opt-in, matching Oto\'s acra.enable=false', () {
    expect(AppSettings().crashReporting, isFalse);
    expect(
      AppSettings.fromJson(const {'crashReporting': true}).crashReporting,
      isTrue,
    );
    expect(
      AppSettings().copyWith(crashReporting: true).toJson()['crashReporting'],
      isTrue,
    );
  });

  test('a new launch starts with no reports', () async {
    expect(await reporter.reports(), isEmpty);
    expect(await reporter.previousCrashReport(), isNull);
  });
}
