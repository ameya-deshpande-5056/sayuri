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
    expect(find.text('0.0.8'), findsOneWidget);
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

  test('the parser handles paragraphs, subheadings, wrapped bullets, and inline markdown', () {
    final entries = parseChangelog('''
## 0.0.8 — 2026-12-18

Intro paragraph with **bold** and `code`.

### Highlights
- **Item one:** wrapped across
  two lines with *italic* text.
- [Link](https://example.com) item
''');
    expect(entries, hasLength(1));
    final blocks = entries.single.blocks;
    expect(blocks.map((b) => b.kind).toList(), [
      ChangelogBlockKind.paragraph,
      ChangelogBlockKind.subheading,
      ChangelogBlockKind.bullet,
      ChangelogBlockKind.bullet,
    ]);
    expect(blocks[2].text, '**Item one:** wrapped across two lines with *italic* text.');

    final spans = parseInlineMarkdown(
      '**bold** `code` *ital* [Site](https://example.com)',
      baseStyle: const TextStyle(fontSize: 14),
      scheme: const ColorScheme.dark(),
    );
    expect(spans.whereType<TextSpan>().any((s) => s.text == 'bold' && s.style?.fontWeight == FontWeight.w700), isTrue);
    expect(spans.whereType<TextSpan>().any((s) => s.text == ' code ' && s.style?.fontFamily == 'monospace'), isTrue);
    expect(spans.whereType<TextSpan>().any((s) => s.text == 'ital' && s.style?.fontStyle == FontStyle.italic), isTrue);
    expect(spans.whereType<TextSpan>().any((s) => s.text == 'Site' && s.style?.decoration == TextDecoration.underline), isTrue);
  });
}
