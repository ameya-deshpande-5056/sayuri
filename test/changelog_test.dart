import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/about/presentation/changelog_page.dart';

void main() {
  test('parses releases and their bullets', () {
    const markdown = '''
# Changelog

## 1.1.0 — 2027-01-02

- Added a thing
- Fixed another thing

## 1.0.0 — 2026-12-04

- First release
''';

    final entries = parseChangelog(markdown);

    expect(entries, hasLength(2));
    expect(entries.first.version, '1.1.0');
    expect(entries.first.date, '2027-01-02');
    expect(entries.first.bullets, ['Added a thing', 'Fixed another thing']);
    expect(entries.last.version, '1.0.0');
    expect(entries.last.bullets, ['First release']);
  });

  test('the bundled changelog has a section for this version', () {
    final file = File('assets/changelog/CHANGELOG.md');
    expect(file.existsSync(), isTrue);
    final entries = parseChangelog(file.readAsStringSync());
    expect(entries, isNotEmpty);
    expect(entries.first.version, '0.0.3.2');
    expect(entries.first.bullets, isNotEmpty);
  });
}
