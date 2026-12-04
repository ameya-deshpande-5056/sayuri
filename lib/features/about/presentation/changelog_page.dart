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

/// One release: a heading such as `1.0.0 — 2026-12-04` and its bullets.
class ChangelogEntry {
  const ChangelogEntry({required this.version, required this.date, required this.bullets});

  final String version;
  final String? date;
  final List<String> bullets;
}

/// Splits the changelog Markdown into releases.
///
/// The parser is deliberately small: it understands `##` headings and `-`
/// bullets, which is all the file uses. Anything else is ignored rather than
/// shown as broken markup.
List<ChangelogEntry> parseChangelog(String markdown) {
  final entries = <ChangelogEntry>[];
  String? version;
  String? date;
  var bullets = <String>[];

  void flush() {
    if (version != null) {
      entries.add(
        ChangelogEntry(version: version, date: date, bullets: bullets),
      );
    }
  }

  for (final raw in markdown.split('\n')) {
    final line = raw.trimRight();
    if (line.startsWith('## ')) {
      flush();
      final heading = line.substring(3).trim();
      final parts = heading.split(RegExp(r'\s+[—–-]\s+'));
      version = parts.first.trim();
      date = parts.length > 1 ? parts.sublist(1).join(' — ').trim() : null;
      bullets = <String>[];
    } else if (version != null && line.trimLeft().startsWith('- ')) {
      bullets.add(line.trimLeft().substring(2).trim());
    }
  }
  flush();
  return entries;
}

class _ReleaseSection extends StatelessWidget {
  const _ReleaseSection({required this.entry});

  final ChangelogEntry entry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
          for (final bullet in entry.bullets)
            Padding(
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
                    child: Text(
                      bullet,
                      style: Theme.of(context)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(height: 1.45),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
