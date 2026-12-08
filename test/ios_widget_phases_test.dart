import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final tool = File('tool/check_ios_widget_phases.py').absolute.path;

  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('sayuri_phases_');
  });

  tearDown(() {
    if (root.existsSync()) root.deleteSync(recursive: true);
  });

  String projectText({
    required List<String> phases,
    bool plistInput = false,
    bool thinPhase = true,
  }) {
    final buffer = StringBuffer()
      ..writeln('// !\$*UTF8*\$!')
      ..writeln('{')
      ..writeln('\tobjects = {')
      ..writeln('\t\tAA00 /* Runner */ = {')
      ..writeln('\t\t\tisa = PBXNativeTarget;')
      ..writeln('\t\t\tbuildPhases = (');
    for (final phase in phases) {
      buffer.writeln('\t\t\t\t$phase,');
    }
    buffer
      ..writeln('\t\t\t);')
      ..writeln('\t\t\tname = Runner;')
      ..writeln('\t\t};');
    if (thinPhase) {
      buffer
        ..writeln('\t\tAA22 /* Thin Binary */ = {')
        ..writeln('\t\t\tisa = PBXShellScriptBuildPhase;')
        ..writeln('\t\t\tinputPaths = (');
      if (plistInput) {
        buffer.writeln('\t\t\t\t"\${TARGET_BUILD_DIR}/\${INFOPLIST_PATH}",');
      }
      buffer
        ..writeln('\t\t\t);')
        ..writeln('\t\t\tname = "Thin Binary";')
        ..writeln('\t\t\tshellScript = "/bin/sh xcode_backend.sh embed_and_thin";')
        ..writeln('\t\t};');
    }
    buffer
      ..writeln('\t};')
      ..writeln('\trootObject = AA00;')
      ..writeln('}');
    return buffer.toString();
  }

  File writeProject(String platform, String text) {
    final file = File('${root.path}/$platform/Runner.xcodeproj/project.pbxproj');
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(text);
    return file;
  }

  Future<ProcessResult> run(String platform, {bool fix = false}) => Process.run(
        'python3',
        [tool, platform, if (fix) '--fix'],
        workingDirectory: root.path,
      );

  List<String> phasesOf(String text) {
    final match =
        RegExp(r'buildPhases = \((.*?)\);', dotAll: true).firstMatch(text)!;
    return RegExp(r'/\* ([^*]+) \*/')
        .allMatches(match.group(1)!)
        .map((m) => m.group(1)!.trim())
        .toList();
  }

  test('rejects the cycle, then fixes it and stays idempotent', () async {
    final file = writeProject(
      'ios',
      projectText(
        phases: const [
          'AA11 /* Run Script */',
          'AA22 /* Thin Binary */',
          'AA33 /* Embed Foundation Extensions */',
        ],
        plistInput: true,
      ),
    );

    final rejected = await run('ios');
    expect(rejected.exitCode, 1);
    expect(rejected.stderr.toString(), contains('Cycle inside Runner'));
    expect(rejected.stderr.toString(), contains('INFOPLIST_PATH'));

    final fixed = await run('ios', fix: true);
    expect(fixed.exitCode, 0);
    expect(fixed.stdout.toString(), contains('moved the embed phase to the top'));
    expect(fixed.stdout.toString(),
        contains('removed the Info.plist input from Thin Binary'));

    final text = file.readAsStringSync();
    expect(phasesOf(text).first, 'Embed Foundation Extensions');
    expect(text, isNot(contains('INFOPLIST_PATH')));
    expect(fixed.stdout.toString(),
        contains('widget embed phase precedes Thin Binary'));

    final again = await run('ios', fix: true);
    expect(again.exitCode, 0);
    expect(again.stdout.toString(), contains('already ordered, nothing to fix'));
    expect(file.readAsStringSync(), text);
  });

  test('drops only the plist input when the order is already right', () async {
    final file = writeProject(
      'ios',
      projectText(
        phases: const [
          'AA33 /* Embed Foundation Extensions */',
          'AA11 /* Run Script */',
          'AA22 /* Thin Binary */',
        ],
        plistInput: true,
      ),
    );
    final before = phasesOf(file.readAsStringSync());

    final fixed = await run('ios', fix: true);
    expect(fixed.exitCode, 0);
    expect(fixed.stdout.toString(),
        contains('removed the Info.plist input from Thin Binary'));
    expect(fixed.stdout.toString(),
        isNot(contains('moved the embed phase')));
    expect(file.readAsStringSync(), isNot(contains('INFOPLIST_PATH')));
    expect(phasesOf(file.readAsStringSync()), before);
  });

  test('a project without an extension is left alone', () async {
    final file = writeProject(
      'ios',
      projectText(
        phases: const ['AA11 /* Run Script */', 'AA22 /* Thin Binary */'],
      ),
    );
    final before = file.readAsStringSync();

    final result = await run('ios', fix: true);
    expect(result.exitCode, 0);
    expect(result.stdout.toString(), contains('nothing to check'));
    expect(file.readAsStringSync(), before);
  });

  test('macOS templates without Thin Binary pass', () async {
    writeProject(
      'macos',
      projectText(
        phases: const ['AA33 /* Embed App Extensions */'],
        thinPhase: false,
      ),
    );
    final result = await run('macos', fix: true);
    expect(result.exitCode, 0);
    expect(result.stdout.toString(), contains('no Thin Binary phase'));
  });

  test('bad usage exits 2', () async {
    final result = await Process.run('python3', [tool, 'macos', 'ios']);
    expect(result.exitCode, 2);
  });

  test('the Ruby injector delegates instead of duplicating the rules', () {
    final ruby = File('tool/configure_widget_targets.rb').readAsStringSync();
    expect(ruby, contains('check_ios_widget_phases.py'));
    expect(ruby, isNot(contains('build_phases')));
    expect(ruby, isNot(contains('input_paths')));
    expect(ruby, isNot(contains('INFOPLIST_PATH')));
  });

  test('CI runs the same guard before the build and after pod install', () {
    final workflow = File('.github/workflows/release.yml').readAsStringSync();
    final ios = RegExp(r'check_ios_widget_phases\.py ios --fix')
        .allMatches(workflow)
        .length;
    final macos = RegExp(r'check_ios_widget_phases\.py macos --fix')
        .allMatches(workflow)
        .length;
    expect(ios, greaterThanOrEqualTo(2));
    expect(macos, greaterThanOrEqualTo(1));
  });
}
