import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/about/presentation/changelog_page.dart';

void main() {
  testWidgets('loads the bundled changelog asset and renders the release',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: ChangelogPage()),
      ),
    );
    // Resolves the asset future, then the FutureBuilder's frame.
    await tester.pumpAndSettle();

    expect(find.text('What’s new'), findsOneWidget);
    // The version heading comes from the Markdown in the bundle, proving the
    // page read the real asset rather than a hard-coded list.
    expect(find.text('0.0.6'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('0.0.1'), 300);
    expect(find.text('0.0.1'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Global sliding player overlay'),
      300,
    );
    expect(find.textContaining('Global sliding player overlay'), findsWidgets);
  });

  test('the parser ignores prose before the first release', () {
    final entries = parseChangelog('# Changelog\n\nSome intro.\n\n## 2.0.0\n- A\n');
    expect(entries, hasLength(1));
    expect(entries.single.version, '2.0.0');
    expect(entries.single.date, isNull);
    expect(entries.single.bullets, ['A']);
  });
}
