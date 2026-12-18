import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../features/about/presentation/about_page.dart';
import '../../features/about/presentation/changelog_page.dart';
import '../../features/albums/presentation/album_detail_page.dart';
import '../../features/albums/presentation/albums_page.dart';
import '../../features/artists/presentation/album_artists_page.dart';
import '../../features/artists/presentation/artist_detail_page.dart';
import '../../features/artists/presentation/artists_page.dart';
import '../../features/backup/presentation/backup_page.dart';
import '../../features/equalizer/presentation/autoeq_page.dart';
import '../../features/equalizer/presentation/equalizer_page.dart';
import '../../features/external/presentation/external_player_page.dart';
import '../../features/folders/presentation/folders_page.dart';
import '../../features/genres/presentation/genres_page.dart';
import '../../features/home/presentation/home_page.dart';
import '../../features/home/presentation/home_section_page.dart';
import '../../features/lyrics/presentation/lyrics_editor_page.dart';
import '../../features/player/presentation/sliding_player_overlay.dart';
import '../../features/playlists/presentation/playlist_detail_page.dart';
import '../../features/playlists/presentation/playlists_page.dart';
import '../../features/search/presentation/search_page.dart';
import '../../features/settings/presentation/settings_page.dart';
import '../../features/settings/presentation/shortcut_categories_page.dart';
import '../../features/settings/presentation/theme_editor_page.dart';
import '../../features/settings/presentation/widgets_preview_page.dart';
import '../../features/shell/presentation/library_shell.dart';
import '../../features/songs/presentation/songs_page.dart';
import '../../features/stats/presentation/stats_page.dart';
import '../../features/tags/presentation/tag_editor_page.dart';
import '../models/models.dart';
import '../settings/app_settings.dart';

/// Honours the route Android forwarded from an intent, if any.
String _initialLocation() {
  final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
  return route.startsWith('/') && route != '/' ? route : '/home';
}

final GoRouter appRouter = GoRouter(
  initialLocation: _initialLocation(),
  observers: [sayuriRouteObserver],
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => LibraryShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(path: '/home', builder: (context, state) => const HomePage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/songs', builder: (context, state) => const SongsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/albums', builder: (context, state) => const AlbumsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/artists', builder: (context, state) => const ArtistsPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/genres', builder: (context, state) => const GenresPage()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/playlists',
            builder: (context, state) => const PlaylistsPage(),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/folders', builder: (context, state) => const FoldersPage()),
        ]),
      ],
    ),
    GoRoute(
      path: '/home-section',
      builder: (context, state) {
        final kindName = state.uri.queryParameters['kind'];
        final kind = HomeRowKind.values.firstWhere(
          (k) => k.name == kindName,
          orElse: () => HomeRowKind.topSongs,
        );
        return HomeSectionPage(kind: kind);
      },
    ),
    GoRoute(
      path: '/album',
      builder: (context, state) => AlbumDetailPage(
        name: state.uri.queryParameters['name'] ?? 'Unknown album',
        artist: state.uri.queryParameters['artist'] ?? 'Unknown artist',
      ),
    ),
    GoRoute(
      path: AlbumArtistsPage.routeName,
      builder: (context, state) => const AlbumArtistsPage(),
    ),
    GoRoute(
      path: '/artist',
      builder: (context, state) => ArtistDetailPage(
        name: state.uri.queryParameters['name'] ?? 'Unknown artist',
      ),
    ),
    GoRoute(
      path: '/genre',
      builder: (context, state) => GenreDetailPage(
        name: state.uri.queryParameters['name'] ?? 'Unknown genre',
      ),
    ),
    GoRoute(
      path: '/playlist',
      builder: (context, state) {
        final id = int.tryParse(state.uri.queryParameters['id'] ?? '');
        final smartName = state.uri.queryParameters['smart'];
        SmartPlaylist? smart;
        for (final value in SmartPlaylist.values) {
          if (value.name == smartName) smart = value;
        }
        return PlaylistDetailPage(playlistId: id, smart: smart);
      },
    ),
    GoRoute(
      path: '/folder',
      builder: (context, state) => FolderBrowserPage(
        path: state.uri.queryParameters['path'] ?? '/',
      ),
    ),
    GoRoute(
      path: '/settings',
      builder: (context, state) => const SettingsPage(),
    ),
    GoRoute(
      path: '/search',
      builder: (context, state) => const SearchPage(),
    ),
    GoRoute(
      path: ThemeEditorPage.routeName,
      builder: (context, state) => const ThemeEditorPage(),
    ),
    GoRoute(
      path: WidgetsPreviewPage.routeName,
      builder: (context, state) => const WidgetsPreviewPage(),
    ),
    GoRoute(
      path: ShortcutCategoriesPage.routeName,
      builder: (context, state) => const ShortcutCategoriesPage(),
    ),
    GoRoute(
      path: '/settings/:section',
      builder: (context, state) => SettingsSectionPage(
        section: state.pathParameters['section'] ?? 'appearance',
      ),
    ),
    GoRoute(
      path: '/equalizer',
      builder: (context, state) => const EqualizerPage(),
    ),
    GoRoute(path: '/autoeq', builder: (context, state) => const AutoEqPage()),
    GoRoute(path: '/stats', builder: (context, state) => const StatsPage()),
    GoRoute(path: '/backup', builder: (context, state) => const BackupPage()),
    GoRoute(path: '/about', builder: (context, state) => const AboutPage()),
    GoRoute(
      path: '/changelog',
      builder: (context, state) => const ChangelogPage(),
    ),
    GoRoute(
      path: '/lyrics-editor',
      builder: (context, state) => LyricsEditorPage(
        songId: int.tryParse(state.uri.queryParameters['song'] ?? '') ?? -1,
      ),
    ),
    GoRoute(
      path: '/tag-editor',
      builder: (context, state) {
        final rawIds = state.uri.queryParameters['songs'];
        final songIds = rawIds == null || rawIds.isEmpty
            ? const <int>[]
            : rawIds
                .split(',')
                .map((s) => int.tryParse(s.trim()))
                .whereType<int>()
                .toList();
        return TagEditorPage(
          songId: int.tryParse(state.uri.queryParameters['song'] ?? '') ?? -1,
          songIds: songIds,
          albumName: state.uri.queryParameters['album'],
          albumArtist: state.uri.queryParameters['artist'],
        );
      },
    ),
    GoRoute(
      path: '/external',
      builder: (context, state) => ExternalPlayerPage(
        path: state.uri.queryParameters['path'] ?? '',
        title: state.uri.queryParameters['title'],
      ),
    ),
  ],
  errorBuilder: (context, state) => Scaffold(
    appBar: AppBar(title: const Text('Not found')),
    body: Center(
      child: Text('No screen for ${state.uri}'),
    ),
  ),
);
