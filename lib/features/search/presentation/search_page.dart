import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/models/models.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';

enum _SearchFilter {
  all('All'),
  songs('Songs'),
  albums('Albums'),
  artists('Artists');

  const _SearchFilter(this.label);
  final String label;
}

/// Unified live search screen with category filter chips.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final TextEditingController _controller = TextEditingController();
  _SearchFilter _filter = _SearchFilter.all;

  @override
  void initState() {
    super.initState();
    _controller.text = ref.read(searchQueryProvider);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = ref.watch(searchQueryProvider);
    final results = ref.watch(searchResultsProvider);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Search songs, albums, artists…',
            border: InputBorder.none,
          ),
          onChanged: (value) {
            ref.read(searchQueryProvider.notifier).state = value;
            setState(() {});
          },
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              onPressed: () {
                _controller.clear();
                ref.read(searchQueryProvider.notifier).state = '';
                setState(() {});
              },
              icon: const Icon(Icons.close_rounded),
            ),
        ],
      ),
      body: Column(
        children: [
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                for (final option in _SearchFilter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(option.label),
                      selected: _filter == option,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _filter = option),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: query.trim().isEmpty
                ? const EmptyState(
                    icon: Icons.search_rounded,
                    title: 'Search your music',
                    message: 'Find songs, albums, and artists across your library.',
                  )
                : results.when(
                    loading: () => const Center(child: CircularProgressIndicator()),
                    error: (error, _) => EmptyState(
                      icon: Icons.error_outline_rounded,
                      title: 'Search failed',
                      message: '$error',
                    ),
                    data: (data) {
                      final showSongs = _filter == _SearchFilter.all ||
                          _filter == _SearchFilter.songs;
                      final showAlbums = _filter == _SearchFilter.all ||
                          _filter == _SearchFilter.albums;
                      final showArtists = _filter == _SearchFilter.all ||
                          _filter == _SearchFilter.artists;

                      final songs = showSongs ? data.songs : const <Song>[];
                      final albums = showAlbums ? data.albums : const <Album>[];
                      final artists =
                          showArtists ? data.artists : const <Artist>[];

                      if (songs.isEmpty && albums.isEmpty && artists.isEmpty) {
                        return const EmptyState(
                          icon: Icons.search_off_rounded,
                          title: 'No matches',
                          message: 'Try another title, artist, or album name.',
                        );
                      }

                      return ListView(
                        padding: const EdgeInsets.only(bottom: 32),
                        children: [
                          if (songs.isNotEmpty) ...[
                            _SectionLabel('Songs (${songs.length})'),
                            for (final song in songs)
                              SongTile(
                                song: song,
                                onTap: () => ref
                                    .read(playerControllerProvider.notifier)
                                    .playSong(song, context: songs),
                              ),
                          ],
                          if (albums.isNotEmpty) ...[
                            _SectionLabel('Albums (${albums.length})'),
                            for (final album in albums)
                              ListTile(
                                leading: AlbumArtwork(
                                  path: album.artworkPath,
                                  label: album.name,
                                  size: 46,
                                  borderRadius: 10,
                                ),
                                title: Text(album.name),
                                subtitle: Text(
                                  '${album.artist} · ${album.songCount} tracks',
                                ),
                                onTap: () => context.push(
                                  '/album?name=${Uri.encodeQueryComponent(album.name)}'
                                  '&artist=${Uri.encodeQueryComponent(album.artist)}',
                                ),
                              ),
                          ],
                          if (artists.isNotEmpty) ...[
                            _SectionLabel('Artists (${artists.length})'),
                            for (final artist in artists)
                              ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: scheme.primaryContainer,
                                  child: Text(
                                    artist.name.isEmpty
                                        ? '?'
                                        : artist.name.substring(0, 1).toUpperCase(),
                                  ),
                                ),
                                title: Text(artist.name),
                                subtitle: Text(
                                  '${artist.albumCount} albums · ${artist.songCount} tracks',
                                ),
                                onTap: () => context.push(
                                  '/artist?name=${Uri.encodeQueryComponent(artist.name)}',
                                ),
                              ),
                          ],
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: Theme.of(context).colorScheme.primary,
            ),
      ),
    );
  }
}
