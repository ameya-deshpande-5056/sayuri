import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../data/lyrics_providers.dart';

/// The in-app lyrics editor: paste, time-sync and save an `.lrc` file.
class LyricsEditorPage extends ConsumerStatefulWidget {
  const LyricsEditorPage({super.key, required this.songId});

  final int songId;

  @override
  ConsumerState<LyricsEditorPage> createState() => _LyricsEditorPageState();
}

class _LyricsEditorPageState extends ConsumerState<LyricsEditorPage> {
  final TextEditingController _controller = TextEditingController();
  bool _loaded = false;
  bool _dirty = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Song? _songFor(List<Song> songs) {
    for (final song in songs) {
      if (song.id == widget.songId) return song;
    }
    return null;
  }

  void _stamp() {
    final state = ref.read(playerControllerProvider);
    final text = _controller.text;
    final selection = _controller.selection;
    final offset = selection.isValid
        ? selection.start
        : text.length;
    final position = state.position;
    final stamp = '[${position.inMinutes.toString().padLeft(2, '0')}:'
        '${(position.inSeconds % 60).toString().padLeft(2, '0')}.'
        '${((position.inMilliseconds % 1000) ~/ 10).toString().padLeft(2, '0')}]';
    final updated = text.substring(0, offset) + stamp + text.substring(offset);
    _controller.text = updated;
    _controller.selection =
        TextSelection.collapsed(offset: offset + stamp.length);
    setState(() => _dirty = true);
  }

  @override
  Widget build(BuildContext context) {
    final songs = ref.watch(allSongsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit lyrics'),
        actions: [
          IconButton(
            tooltip: 'Insert timestamp at cursor',
            onPressed: _stamp,
            icon: const Icon(Icons.timer_rounded),
          ),
          IconButton(
            tooltip: 'Save lyrics',
            onPressed: () => _save(context, songs.valueOrNull ?? const []),
            icon: const Icon(Icons.save_rounded),
          ),
        ],
      ),
      body: songs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Could not open this song',
          message: '$error',
        ),
        data: (list) {
          final song = _songFor(list);
          if (song == null) {
            return const EmptyState(
              icon: Icons.music_off_rounded,
              title: 'Song not found',
              message: 'It may have been removed since the last scan.',
            );
          }
          if (!_loaded) {
            _loaded = true;
            final existing =
                LyricsFileStore.readSidecar(song) ?? LyricsFileStore.readEmbedded(song);
            _controller.text = existing?.toLrc() ?? '';
          }
          final parsed = LrcParser.parse(_controller.text);
          final player = ref.read(playerControllerProvider.notifier);
          return Column(
            children: [
              ListTile(
                leading: AlbumArtwork(
                  path: song.artworkPath,
                  label: song.displayAlbum,
                  size: 44,
                  borderRadius: 10,
                ),
                title: Text(song.title, maxLines: 1),
                subtitle: Text(song.displayArtist, maxLines: 1),
                trailing: IconButton(
                  tooltip: 'Play along',
                  onPressed: () => player.playSong(song, context: list),
                  icon: const Icon(Icons.play_arrow_rounded),
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Chip(
                      avatar: Icon(
                        parsed.isSynced
                            ? Icons.timer_rounded
                            : Icons.notes_rounded,
                        size: 16,
                      ),
                      label: Text(
                        parsed.isSynced
                            ? '${parsed.lines.length} timed lines'
                            : 'Plain text',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _lookupOnline(context, song),
                      icon: const Icon(Icons.cloud_download_rounded),
                      label: const Text('Look up online'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _controller,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(fontFamily: 'monospace', height: 1.5),
                    onChanged: (_) => setState(() => _dirty = true),
                    decoration: const InputDecoration(
                      hintText:
                          '[00:12.40]First line\n[00:18.10]Second line\n\n'
                          'Paste lyrics here, then press the timer button to '
                          'stamp the current playback position at the cursor.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _delete(context, song),
                        child: const Text('Delete .lrc'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () =>
                            _save(context, songs.valueOrNull ?? const []),
                        child: Text(_dirty ? 'Save lyrics' : 'Saved'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _save(BuildContext context, List<Song> songs) async {
    final song = _songFor(songs);
    if (song == null) return;
    final lyrics = LrcParser.parse(_controller.text);
    try {
      await LyricsFileStore.save(song, lyrics);
      try {
        await LyricsFileStore.saveEmbedded(song, lyrics);
      } catch (_) {
        // Sidecar .lrc is already saved; ignore if the container is read-only.
      }
      if (!context.mounted) return;
      setState(() => _dirty = false);
      ref.invalidate(songLyricsProvider(song.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Saved ${parsed(lyrics)} for ${song.title}',
          ),
        ),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save lyrics: $error')),
      );
    }
  }

  static String parsed(Lyrics lyrics) =>
      lyrics.isSynced ? '${lyrics.lines.length} timed lines' : 'plain lyrics';

  Future<void> _delete(BuildContext context, Song song) async {
    final confirmed = await confirm(
      context,
      title: 'Delete lyrics file?',
      message: 'The .lrc next to ${song.title} is removed from disk.',
      action: 'Delete',
    );
    if (!confirmed) return;
    await LyricsFileStore.deleteSidecar(song);
    if (!context.mounted) return;
    _controller.clear();
    ref.invalidate(songLyricsProvider(song.id));
  }

  Future<void> _lookupOnline(BuildContext context, Song song) async {
    final result = await ref.read(songLyricsProvider(song.id).future);
    if (!context.mounted) return;
    if (result.lyrics.isEmpty) {
      final summary = result.providerErrorSummary;
      final base = result.error ?? 'No lyrics were found online.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(summary == null ? base : '$base\n$summary'),
        ),
      );
      return;
    }
    final replace = await confirm(
      context,
      title: 'Use ${result.provider} lyrics?',
      message: 'This replaces the text in the editor. Save to keep it.',
      action: 'Use lyrics',
    );
    if (!replace) return;
    _controller.text = result.lyrics.toLrc();
    setState(() => _dirty = true);
  }
}
