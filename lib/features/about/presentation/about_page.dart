import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../library/data/library_providers.dart';

/// About Sayuri: version, design notes and licences.
class AboutPage extends ConsumerWidget {
  const AboutPage({super.key});

  static const String version = '1.0.0';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final summary = ref.watch(librarySummaryProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('About')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: LinearGradient(
                          colors: [scheme.primary, scheme.tertiary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: Icon(Icons.graphic_eq_rounded,
                          color: scheme.onPrimary, size: 34),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Sayuri',
                            style: Theme.of(context)
                                .textTheme
                                .headlineMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Music player · version $version',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Sayuri plays the music you already own. It reads tags, '
                  'artwork and play counts on the device, keeps your favourites, '
                  'playlists and history in a local database, and never uploads '
                  'your library. Every icon, colour, illustration and line of '
                  'copy in this app was drawn or written for Sayuri.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                ),
              ],
            ),
          ),
          const Divider(),
          summary.maybeWhen(
            data: (data) => ListTile(
              leading: const Icon(Icons.library_music_rounded),
              title: const Text('Your library'),
              subtitle: Text(
                '${data.songs} songs · ${data.albums} albums · '
                '${data.artists} artists · ${data.formats.join(', ')}',
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Design'),
            subtitle: const Text(
              'Material 3 with Material You dynamic colour, AMOLED black and '
              'ten now-playing themes.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.offline_bolt_outlined),
            title: const Text('Offline first'),
            subtitle: const Text(
              'The library, stats and recommendations are computed on this '
              'device. Online lookups only run when you ask for them.',
            ),
          ),
          ListTile(
            leading: const Icon(Icons.equalizer_rounded),
            title: const Text('Equalizer'),
            onTap: () => context.push('/equalizer'),
            trailing: const Icon(Icons.chevron_right_rounded),
          ),
          ListTile(
            leading: const Icon(Icons.new_releases_outlined),
            title: const Text("What's new"),
            subtitle: const Text('Release notes for this and earlier builds'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/changelog'),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Open-source licences'),
            subtitle: const Text('Packages bundled with Sayuri'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Sayuri',
              applicationVersion: version,
              applicationLegalese: 'Clean-room, open-source music player.',
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
            child: Text(
              'Sayuri is an independent project. Its feature set was inspired '
              'by the way people expect a local music player to work; no code, '
              'assets or copy from any other app is included.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
