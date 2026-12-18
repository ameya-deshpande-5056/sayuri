import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Shows the release history bundled with the app (G25).
///
/// The changelog is one Markdown file, `assets/changelog/CHANGELOG.md`, which is
/// also the source of the release notes on GitHub. Keeping one copy means the
/// app and the release page can never disagree.
class ChangelogPage extends StatefulWidget {
  const ChangelogPage({super.key});

  static const assetPath = 'assets/changelog/CHANGELOG.md';

  @override
  State<ChangelogPage> createState() => _ChangelogPageState();
}

class _ChangelogPageState extends State<ChangelogPage> {
  late Future<List<ChangelogEntry>> _entries;

  @override
  void initState() {
    super.initState();
    _entries = _load();
  }

  Future<List<ChangelogEntry>> _load() async {
    final raw = await rootBundle.loadString(ChangelogPage.assetPath);
    return parseChangelog(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('What’s new')),
      body: FutureBuilder<List<ChangelogEntry>>(
        future: _entries,
        builder: (context, snapshot) {
          final entries = snapshot.data;
          if (entries == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              for (final entry in entries) _ReleaseSection(entry: entry),
            ],
          );
        },
      ),
    );
  }
}

enum ChangelogBlockKind { paragraph, subheading, bullet }

class ChangelogBlock {
  const ChangelogBlock({required this.kind, required this.text});

  final ChangelogBlockKind kind;
  final String text;
}

/// One release: a heading such as `1.0.0 — 2026-12-04` and its Markdown blocks.
class ChangelogEntry {
  const ChangelogEntry({
    required this.version,
    required this.date,
    required this.bullets,
    this.blocks = const [],
  });

  final String version;
  final String? date;
  final List<String> bullets;
  final List<ChangelogBlock> blocks;
}

/// Parses `CHANGELOG.md` into releases, supporting `##` release headings,
/// `###` subheadings, multi-line `-` / `*` bullets, and prose paragraphs.
List<ChangelogEntry> parseChangelog(String markdown) {
  final entries = <ChangelogEntry>[];
  String? version;
  String? date;
  var blocks = <ChangelogBlock>[];
  var paragraphBuffer = <String>[];

  void flushParagraph() {
    if (paragraphBuffer.isEmpty) return;
    blocks.add(
      ChangelogBlock(
        kind: ChangelogBlockKind.paragraph,
        text: paragraphBuffer.join(' '),
      ),
    );
    paragraphBuffer = <String>[];
  }

  void flushEntry() {
    flushParagraph();
    if (version != null) {
      final bullets = [
        for (final b in blocks)
          if (b.kind == ChangelogBlockKind.bullet) b.text,
      ];
      entries.add(
        ChangelogEntry(
          version: version,
          date: date,
          bullets: bullets,
          blocks: blocks,
        ),
      );
    }
  }

  for (final raw in markdown.split('\n')) {
    final line = raw.trimRight();
    final trimmed = line.trim();

    if (line.startsWith('## ')) {
      flushEntry();
      final heading = line.substring(3).trim();
      final parts = heading.split(RegExp(r'\s+[—–-]\s+'));
      version = parts.first.trim();
      date = parts.length > 1 ? parts.sublist(1).join(' — ').trim() : null;
      blocks = <ChangelogBlock>[];
      paragraphBuffer = <String>[];
      continue;
    }

    if (version == null) continue;

    if (trimmed.isEmpty) {
      flushParagraph();
      continue;
    }

    if (trimmed.startsWith('### ')) {
      flushParagraph();
      blocks.add(
        ChangelogBlock(
          kind: ChangelogBlockKind.subheading,
          text: trimmed.substring(4).trim(),
        ),
      );
      continue;
    }

    final isBulletStart =
        trimmed.startsWith('- ') || trimmed.startsWith('* ');
    if (isBulletStart && !line.startsWith('  ')) {
      flushParagraph();
      blocks.add(
        ChangelogBlock(
          kind: ChangelogBlockKind.bullet,
          text: trimmed.substring(2).trim(),
        ),
      );
      continue;
    }

    // Continuation line of a wrapped bullet item.
    if (blocks.isNotEmpty &&
        blocks.last.kind == ChangelogBlockKind.bullet &&
        paragraphBuffer.isEmpty &&
        (line.startsWith('  ') || line.startsWith('\t'))) {
      final prev = blocks.removeLast();
      blocks.add(
        ChangelogBlock(
          kind: ChangelogBlockKind.bullet,
          text: '${prev.text} $trimmed',
        ),
      );
      continue;
    }

    paragraphBuffer.add(trimmed);
  }
  flushEntry();
  return entries;
}

/// Parses inline Markdown (`**bold**`, `*italic*`, `` `code` ``, `[text](url)`)
/// into styled [InlineSpan]s.
List<InlineSpan> parseInlineMarkdown(
  String text, {
  required TextStyle baseStyle,
  required ColorScheme scheme,
}) {
  final pattern = RegExp(
    r'(\*\*[^*]+\*\*|__[^_]+__|`[^`]+`|\[[^\]]+\]\([^)]+\)|\*[^*]+\*|_[^_]+_)',
  );
  final spans = <InlineSpan>[];
  var cursor = 0;

  for (final match in pattern.allMatches(text)) {
    if (match.start > cursor) {
      spans.add(
        TextSpan(text: text.substring(cursor, match.start), style: baseStyle),
      );
    }
    final token = match.group(0)!;
    if ((token.startsWith('**') && token.endsWith('**')) ||
        (token.startsWith('__') && token.endsWith('__'))) {
      spans.add(
        TextSpan(
          text: token.substring(2, token.length - 2),
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (token.startsWith('`') && token.endsWith('`')) {
      spans.add(
        TextSpan(
          text: ' ${token.substring(1, token.length - 1)} ',
          style: baseStyle.copyWith(
            fontFamily: 'monospace',
            fontSize: (baseStyle.fontSize ?? 14) * 0.9,
            color: scheme.primary,
            backgroundColor: scheme.surfaceContainerHighest,
          ),
        ),
      );
    } else if (token.startsWith('[')) {
      final split = token.indexOf('](');
      final label = split > 1 ? token.substring(1, split) : token;
      spans.add(
        TextSpan(
          text: label,
          style: baseStyle.copyWith(
            color: scheme.primary,
            decoration: TextDecoration.underline,
          ),
        ),
      );
    } else {
      spans.add(
        TextSpan(
          text: token.substring(1, token.length - 1),
          style: baseStyle.copyWith(fontStyle: FontStyle.italic),
        ),
      );
    }
    cursor = match.end;
  }

  if (cursor < text.length) {
    spans.add(TextSpan(text: text.substring(cursor), style: baseStyle));
  }
  return spans;
}

class _ReleaseSection extends StatelessWidget {
  const _ReleaseSection({required this.entry});

  final ChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bodyStyle =
        Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45) ??
            const TextStyle(fontSize: 14, height: 1.45);
    final blocks = entry.blocks.isNotEmpty
        ? entry.blocks
        : [
            for (final bullet in entry.bullets)
              ChangelogBlock(kind: ChangelogBlockKind.bullet, text: bullet),
          ];

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                entry.version,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (entry.date != null) ...[
                const SizedBox(width: 8),
                Text(
                  entry.date!,
                  style: Theme.of(context)
                      .textTheme
                      .labelSmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          for (final block in blocks)
            switch (block.kind) {
              ChangelogBlockKind.subheading => Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 6),
                  child: Text(
                    block.text,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ChangelogBlockKind.paragraph => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text.rich(
                    TextSpan(
                      children: parseInlineMarkdown(
                        block.text,
                        baseStyle: bodyStyle,
                        scheme: scheme,
                      ),
                    ),
                  ),
                ),
              ChangelogBlockKind.bullet => Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 7, right: 8),
                        child: Container(
                          width: 4,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            children: parseInlineMarkdown(
                              block.text,
                              baseStyle: bodyStyle,
                              scheme: scheme,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            },
        ],
      ),
    );
  }
}
