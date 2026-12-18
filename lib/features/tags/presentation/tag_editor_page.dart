import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/models/models.dart';
import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/library_providers.dart';
import '../../player/data/player_controller.dart';
import '../data/metadata_providers.dart';
import '../data/scoped_tag_writer.dart';
import '../data/tag_io.dart';

/// A picked cover file: its bytes plus the file name (used for the MIME type).
typedef PickedArtwork = ({Uint8List bytes, String name});

/// Opens the platform picker for a cover image.
///
/// Injected through [tagArtworkPickerProvider] so tests can exercise the
/// editor's cover field and the tag write without a native dialog.
Future<PickedArtwork?> pickArtworkWithFilePicker() async {
  final result = await FilePicker.pickFiles(
    type: FileType.image,
    dialogTitle: 'Choose cover art',
  );
  if (result.isEmpty) return null;
  final file = result.single;
  final bytes = await file.readAsBytes();
  if (bytes.isEmpty) return null;
  return (bytes: bytes, name: file.name);
}

final tagArtworkPickerProvider = Provider<Future<PickedArtwork?> Function()>(
  (ref) => pickArtworkWithFilePicker,
);

final metadataCandidatesProvider =
    FutureProvider.family<List<MetadataCandidate>, int>((ref, songId) async {
  final songs = await ref.watch(allSongsProvider.future);
  Song? song;
  for (final candidate in songs) {
    if (candidate.id == songId) {
      song = candidate;
      break;
    }
  }
  if (song == null) return const [];
  return ref.watch(metadataServiceProvider).search(song);
});

/// Reads and writes embedded tags and cover art for one or more songs.
class TagEditorPage extends ConsumerStatefulWidget {
  const TagEditorPage({
    super.key,
    required this.songId,
    this.songIds = const [],
    this.albumName,
    this.albumArtist,
  });

  final int songId;
  final List<int> songIds;
  final String? albumName;
  final String? albumArtist;

  @override
  ConsumerState<TagEditorPage> createState() => _TagEditorPageState();
}

class _TagEditorPageState extends ConsumerState<TagEditorPage> {
  final _title = TextEditingController();
  final _artist = TextEditingController();
  final _albumArtist = TextEditingController();
  final _album = TextEditingController();
  final _genre = TextEditingController();
  final _year = TextEditingController();
  final _track = TextEditingController();
  final _disc = TextEditingController();
  final _composer = TextEditingController();
  String _releaseType = '';
  Uint8List? _artwork;
  String? _artworkMime;
  String? _lyrics;
  bool _loaded = false;
  bool _saving = false;
  String? _status;

  @override
  void dispose() {
    for (final controller in [
      _title,
      _artist,
      _albumArtist,
      _album,
      _genre,
      _year,
      _track,
      _disc,
      _composer,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _isAlbumMode => widget.albumName != null;

  List<int> get _effectiveIds => widget.songIds.isNotEmpty
      ? widget.songIds
      : (widget.songId >= 0 ? [widget.songId] : const []);

  bool get _isBatch => _isAlbumMode || _effectiveIds.length > 1;

  List<Song> _selectedSongs(List<Song> all, {List<Song>? albumSongs}) {
    if (_isAlbumMode && albumSongs != null) return albumSongs;
    final ids = _effectiveIds.toSet();
    return [for (final s in all) if (ids.contains(s.id)) s];
  }

  void _loadFromTags(AudioTags tags, Song song) {
    _title.text = tags.title ?? song.title;
    _artist.text = tags.artist ?? song.artist ?? '';
    _albumArtist.text = tags.albumArtist ?? song.albumArtist ?? '';
    _album.text = tags.album ?? song.album ?? '';
    _genre.text = tags.genre ?? song.genre ?? '';
    _year.text = tags.year?.toString() ?? song.year?.toString() ?? '';
    _track.text = tags.trackNumber?.toString() ?? song.trackNumber?.toString() ?? '';
    _disc.text = tags.discNumber?.toString() ?? song.discNumber?.toString() ?? '';
    _composer.text = tags.composer ?? song.composer ?? '';
    _releaseType = tags.releaseType ?? song.releaseType ?? '';
    _artwork = tags.artwork;
    _artworkMime = tags.artworkMime;
    _lyrics = tags.lyrics;
  }

  void _loadBatch(List<Song> selected) {
    String? common(String? Function(Song) pick) {
      final values = selected.map((s) => pick(s)?.trim() ?? '').toSet();
      return values.length == 1 && values.first.isNotEmpty ? values.first : null;
    }

    if (!_isAlbumMode) {
      _artist.text = common((s) => s.artist) ?? '';
    }
    _albumArtist.text = common((s) => s.albumArtist) ?? '';
    _album.text = common((s) => s.album) ?? (widget.albumName ?? '');
    _genre.text = common((s) => s.genre) ?? '';
    _year.text = common((s) => s.year?.toString()) ?? '';
    _releaseType = common((s) => s.releaseType) ?? '';
    if (selected.isNotEmpty) {
      try {
        final firstTags = TagIO.read(File(selected.first.path));
        _artwork = firstTags.artwork;
        _artworkMime = firstTags.artworkMime;
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    final songs = _isAlbumMode
        ? ref.watch(
            albumSongsProvider((widget.albumName!, widget.albumArtist ?? '')),
          )
        : ref.watch(allSongsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isAlbumMode
              ? 'Edit album tags'
              : (_isBatch ? 'Edit tags (${_effectiveIds.length})' : 'Edit tags'),
        ),
        actions: [
          if (!_isBatch || _isAlbumMode)
            IconButton(
              tooltip: 'Find metadata online',
              onPressed: () => _showCandidates(context, songs.valueOrNull ?? const []),
              icon: const Icon(Icons.travel_explore_rounded),
            ),
          IconButton(
            tooltip: 'Save tags',
            onPressed: _saving
                ? null
                : () => _save(context, songs.valueOrNull ?? const []),
            icon: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_rounded),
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
          final selected = _isAlbumMode ? list : _selectedSongs(list);
          if (selected.isEmpty) {
            return const EmptyState(
              icon: Icons.music_off_rounded,
              title: 'Song not found',
              message: 'It may have been removed since the last scan.',
            );
          }
          final song = selected.first;
          if (!_loaded) {
            _loaded = true;
            if (_isBatch) {
              _loadBatch(selected);
            } else {
              try {
                _loadFromTags(TagIO.read(File(song.path)), song);
              } catch (_) {
                _loadFromTags(const AudioTags(), song);
              }
            }
          }
          final scheme = Theme.of(context).colorScheme;
          final settings = ref.watch(settingsProvider);
          final delimiters = TagDelimiters(
            artists: settings.delimiters.artists,
            genres: settings.delimiters.genres,
            artistWords: settings.delimiters.artistWords,
            multipleArtists: settings.multipleArtistsSupport,
            multipleGenres: settings.multipleGenresSupport,
          );
          final artists = splitArtists(_artist.text, delimiters: delimiters);
          final genres = splitGenres(_genre.text, delimiters: delimiters);
          return ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 84,
                        height: 84,
                        child: _artwork != null
                            ? Image.memory(
                                _artwork!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => AlbumArtwork(
                                  path: song.artworkPath,
                                  label: song.displayAlbum,
                                  size: 84,
                                ),
                              )
                            : AlbumArtwork(
                                path: song.artworkPath,
                                label: song.displayAlbum,
                                size: 84,
                              ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            File(song.path).path.split('/').last,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${song.format?.toUpperCase() ?? 'audio'} · '
                            '${song.bitrate == null ? 'unknown bitrate' : '${song.bitrate} kbps'}',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: [
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _showCandidates(context, list),
                                icon: const Icon(
                                  Icons.travel_explore_rounded,
                                  size: 18,
                                ),
                                label: const Text('Find artwork & metadata'),
                              ),
                              OutlinedButton.icon(
                                onPressed: _pickLocalArtwork,
                                icon: const Icon(
                                  Icons.image_outlined,
                                  size: 18,
                                ),
                                label: const Text('Choose image'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (_status != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Card(
                    color: scheme.tertiaryContainer,
                    child: ListTile(
                      leading: Icon(Icons.info_outline_rounded,
                          color: scheme.onTertiaryContainer),
                      title: Text(
                        _status!,
                        style: TextStyle(color: scheme.onTertiaryContainer),
                      ),
                    ),
                  ),
                ),
              if (_isAlbumMode)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
                  child: Card(
                    color: scheme.secondaryContainer,
                    child: ListTile(
                      leading: Icon(
                        Icons.album_rounded,
                        color: scheme.onSecondaryContainer,
                      ),
                      title: Text(
                        'Editing album tags across ${selected.length} track${selected.length == 1 ? '' : 's'}',
                        style: TextStyle(color: scheme.onSecondaryContainer),
                      ),
                      subtitle: Text(
                        'Track titles, artists, track numbers and composers are preserved.',
                        style: TextStyle(
                          color: scheme.onSecondaryContainer.withValues(alpha: 0.85),
                        ),
                      ),
                    ),
                  ),
                ),
              if (!_isBatch) _Field(controller: _title, label: 'Title'),
              if (!_isAlbumMode) _Field(controller: _artist, label: 'Artist'),
              if (artists.length > 1)
                _SplitPreview(
                  label: 'Artists after splitting',
                  values: artists,
                ),
              _Field(controller: _albumArtist, label: 'Album artist'),
              _Field(controller: _album, label: 'Album'),
              _Field(controller: _genre, label: 'Genre'),
              if (genres.length > 1)
                _SplitPreview(
                  label: 'Genres after splitting',
                  values: genres,
                ),
              Row(
                children: [
                  Expanded(child: _Field(controller: _year, label: 'Year', number: true)),
                  if (!_isBatch) ...[
                    Expanded(child: _Field(controller: _track, label: 'Track', number: true)),
                    Expanded(child: _Field(controller: _disc, label: 'Disc', number: true)),
                  ],
                ],
              ),
              if (!_isBatch) _Field(controller: _composer, label: 'Composer'),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                child: DropdownButtonFormField<String>(
                  initialValue: _releaseType.isEmpty ? null : _releaseType,
                  decoration: const InputDecoration(
                    labelText: 'Release type',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.all(Radius.circular(14)),
                    ),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Album', child: Text('Album')),
                    DropdownMenuItem(value: 'EP', child: Text('EP')),
                    DropdownMenuItem(value: 'Single', child: Text('Single')),
                    DropdownMenuItem(value: 'Live', child: Text('Live')),
                    DropdownMenuItem(value: 'Remix', child: Text('Remix')),
                    DropdownMenuItem(
                      value: 'Compilation',
                      child: Text('Compilation'),
                    ),
                  ],
                  onChanged: (value) =>
                      setState(() => _releaseType = value ?? ''),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(
                  'Sayuri writes ID3v2.4 (MP3), FLAC, Ogg/Opus and M4A/MP4 tags; '
                  'other containers are read but not written yet, so their '
                  'files stay untouched.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _save(BuildContext context, List<Song> songs) async {
    final selected = _isAlbumMode ? songs : _selectedSongs(songs);
    if (selected.isEmpty) return;
    setState(() {
      _saving = true;
      _status = null;
    });
    if (_isBatch) {
      await _saveBatch(context, selected);
      return;
    }
    final song = selected.first;
    final tags = AudioTags(
      title: _title.text.trim(),
      artist: _artist.text.trim(),
      albumArtist: _albumArtist.text.trim(),
      album: _album.text.trim(),
      genre: _genre.text.trim(),
      year: int.tryParse(_year.text.trim()),
      trackNumber: int.tryParse(_track.text.trim()),
      discNumber: int.tryParse(_disc.text.trim()),
      composer: _composer.text.trim(),
      releaseType: _releaseType.trim(),
      replayGainTrack: song.replayGainTrack,
      replayGainAlbum: song.replayGainAlbum,
      lyrics: _lyrics,
    );
    try {
      await ScopedTagWriter.write(
        File(song.path),
        tags,
        artwork: _artwork,
        artworkMime: _artworkMime,
      );
      await ref.read(databaseProvider).updateTags(
            song.id,
            title: tags.title ?? song.title,
            artist: tags.artist ?? '',
            album: tags.album ?? '',
            albumArtist: tags.albumArtist ?? '',
            genre: tags.genre ?? '',
            year: tags.year,
            trackNumber: tags.trackNumber,
            discNumber: tags.discNumber,
            composer: tags.composer,
            releaseType: tags.releaseType,
            replayGainTrack: tags.replayGainTrack,
            replayGainAlbum: tags.replayGainAlbum,
          );
      if (!context.mounted) return;
      ref.read(libraryRevisionProvider.notifier).state++;
      setState(() => _status = 'Tags written to disk');
    } on TagWriteException catch (error) {
      setState(() => _status = error.message);
    } catch (error) {
      setState(() => _status = 'Could not write tags: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveBatch(BuildContext context, List<Song> selected) async {
    final artist = _isAlbumMode ? '' : _artist.text.trim();
    final albumArtist = _albumArtist.text.trim();
    final album = _album.text.trim();
    final genre = _genre.text.trim();
    final year = int.tryParse(_year.text.trim());
    final releaseType = _releaseType.trim();
    var updated = 0;
    String? lastError;
    try {
      for (final song in selected) {
        try {
          final existing = TagIO.read(File(song.path));
          final merged = existing.copyWith(
            artist: artist.isNotEmpty ? artist : existing.artist,
            albumArtist:
                albumArtist.isNotEmpty ? albumArtist : existing.albumArtist,
            album: album.isNotEmpty ? album : existing.album,
            genre: genre.isNotEmpty ? genre : existing.genre,
            year: year ?? existing.year,
            releaseType:
                releaseType.isNotEmpty ? releaseType : existing.releaseType,
          );
          await ScopedTagWriter.write(
            File(song.path),
            merged,
            artwork: _artwork ?? existing.artwork,
            artworkMime: _artwork != null ? _artworkMime : existing.artworkMime,
          );
          await ref.read(databaseProvider).updateTags(
                song.id,
                title: song.title,
                artist: merged.artist ?? (song.artist ?? ''),
                album: merged.album ?? (song.album ?? ''),
                albumArtist: merged.albumArtist ?? (song.albumArtist ?? ''),
                genre: merged.genre ?? (song.genre ?? ''),
                year: merged.year,
                trackNumber: song.trackNumber,
                discNumber: song.discNumber,
                composer: song.composer,
                releaseType: merged.releaseType ?? song.releaseType,
                replayGainTrack: song.replayGainTrack,
                replayGainAlbum: song.replayGainAlbum,
              );
          updated++;
        } catch (error) {
          lastError = '$error';
        }
      }
      if (!context.mounted) return;
      ref.read(libraryRevisionProvider.notifier).state++;
      setState(() {
        _status = lastError == null
            ? 'Updated tags for $updated songs'
            : 'Updated $updated/${selected.length} songs ($lastError)';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Attaches a cover from the device.
  ///
  /// Oto allows local artwork picking (G17); Sayuri previously could only pull
  /// artwork from an online provider, which is useless for private or unusual
  /// releases. The bytes are held until the user saves, then embedded by the
  /// normal tag writer.
  Future<void> _pickLocalArtwork() async {
    try {
      final picked = await ref.read(tagArtworkPickerProvider)();
      if (picked == null) return;
      final bytes = picked.bytes;
      if (bytes.isEmpty) return;
      if (!mounted) return;
      setState(() {
        _artwork = bytes;
        _artworkMime = _mimeFromName(picked.name);
        _status = 'Artwork loaded from ${picked.name}. Save to embed it.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _status = 'Could not read that image: $error');
    }
  }

  static String _mimeFromName(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    return 'image/jpeg';
  }

  Future<void> _showCandidates(BuildContext context, List<Song> songs) async {
    Song? found;
    if (_isAlbumMode && songs.isNotEmpty) {
      found = songs.first;
    } else {
      for (final candidate in songs) {
        if (candidate.id == widget.songId) found = candidate;
      }
    }
    final song = found;
    if (song == null) return;
    final candidates = await showModalBottomSheet<List<MetadataCandidate>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _CandidateSheet(songId: song.id),
    );
    if (candidates == null || candidates.isEmpty) return;
    final chosen = candidates.first;

    // Oto shows a side-by-side "yours vs source" merge instead of overwriting
    // every field (G43). Each row is opt-in, so a good local title is never
    // replaced by a worse online one.
    final suggestions = <String, ({String label, String yours, String theirs})>{
      'title': (label: 'Title', yours: _title.text, theirs: chosen.title),
      'artist': (label: 'Artist', yours: _artist.text, theirs: chosen.artist),
      'album': (
        label: 'Album',
        yours: _album.text,
        theirs: chosen.album ?? '',
      ),
      'albumArtist': (
        label: 'Album artist',
        yours: _albumArtist.text,
        theirs: chosen.albumArtist ?? '',
      ),
      'year': (
        label: 'Year',
        yours: _year.text,
        theirs: chosen.year?.toString() ?? '',
      ),
      'track': (
        label: 'Track',
        yours: _track.text,
        theirs: chosen.trackNumber?.toString() ?? '',
      ),
    };
    if (!context.mounted) return;
    final selected = await showModalBottomSheet<Set<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => _TagMergeSheet(
        source: chosen.source,
        fields: suggestions,
        offersArtwork: (chosen.artworkUrl?.isNotEmpty ?? false) ||
            (chosen.musicBrainzId?.isNotEmpty ?? false),
      ),
    );
    if (selected == null) return;
    setState(() {
      if (selected.contains('title') && chosen.title.isNotEmpty) {
        _title.text = chosen.title;
      }
      if (selected.contains('artist') && chosen.artist.isNotEmpty) {
        _artist.text = chosen.artist;
      }
      final album = chosen.album;
      if (selected.contains('album') && album != null && album.isNotEmpty) {
        _album.text = album;
      }
      final albumArtist = chosen.albumArtist;
      if (selected.contains('albumArtist') &&
          albumArtist != null &&
          albumArtist.isNotEmpty) {
        _albumArtist.text = albumArtist;
      }
      if (selected.contains('year') && chosen.year != null) {
        _year.text = '${chosen.year}';
      }
      if (selected.contains('track') && chosen.trackNumber != null) {
        _track.text = '${chosen.trackNumber}';
      }
      _status = 'Merged ${selected.length} fields from ${chosen.source}. '
          'Save to write the file.';
    });
    if (!selected.contains('artwork')) return;
    var url = chosen.artworkUrl;
    final mbid = chosen.musicBrainzId;
    if ((url == null || url.isEmpty) && mbid != null && mbid.isNotEmpty) {
      url = coverArtUrl(mbid);
    }
    if (url == null || !mounted) return;
    final imageUrl = url;
    try {
      final response = await http.get(Uri.parse(imageUrl));
      if (response.statusCode == 200) {
        setState(() {
          _artwork = response.bodyBytes;
          _artworkMime = imageUrl.contains('.png') ? 'image/png' : 'image/jpeg';
        });
      }
    } catch (_) {
      // Artwork download is best effort.
    }
  }
}

/// Side-by-side "yours vs source" merge shown after an online lookup (G43).
class _TagMergeSheet extends StatefulWidget {
  const _TagMergeSheet({
    required this.source,
    required this.fields,
    required this.offersArtwork,
  });

  final String source;
  final Map<String, ({String label, String yours, String theirs})> fields;
  final bool offersArtwork;

  @override
  State<_TagMergeSheet> createState() => _TagMergeSheetState();
}

class _TagMergeSheetState extends State<_TagMergeSheet> {
  late final Set<String> _selected = {
    for (final entry in widget.fields.entries)
      if (entry.value.theirs.trim().isNotEmpty &&
          entry.value.theirs.trim() != entry.value.yours.trim())
        entry.key,
    if (widget.offersArtwork) 'artwork',
  };

  @override
  Widget build(BuildContext context) {
    final entries = widget.fields.entries
        .where((entry) => entry.value.theirs.trim().isNotEmpty)
        .toList();
    return SafeArea(
      child: FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          children: [
            SectionHeader(
              title: 'Merge from ${widget.source}',
              subtitle: 'Tick the values to keep from the online source',
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final entry in entries)
                    CheckboxListTile(
                      value: _selected.contains(entry.key),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selected.add(entry.key);
                        } else {
                          _selected.remove(entry.key);
                        }
                      }),
                      title: Text(entry.value.label),
                      subtitle: Text(
                        'Yours: ${entry.value.yours.trim().isEmpty ? '—' : entry.value.yours}\n'
                        'Source: ${entry.value.theirs}',
                      ),
                      isThreeLine: true,
                    ),
                  if (widget.offersArtwork)
                    CheckboxListTile(
                      value: _selected.contains('artwork'),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selected.add('artwork');
                        } else {
                          _selected.remove('artwork');
                        }
                      }),
                      title: const Text('Cover art'),
                      subtitle: const Text('Replace the embedded cover'),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.pop(context, _selected),
                      icon: const Icon(Icons.merge_rounded),
                      label: Text('Merge ${_selected.length} fields'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.controller,
    required this.label,
    this.number = false,
  });

  final TextEditingController controller;
  final String label;
  final bool number;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: TextField(
        controller: controller,
        keyboardType: number ? TextInputType.number : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
        ),
      ),
    );
  }
}

class _SplitPreview extends StatelessWidget {
  const _SplitPreview({required this.label, required this.values});

  final String label;
  final List<String> values;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final value in values)
                  Chip(
                    label: Text(value),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CandidateSheet extends ConsumerWidget {
  const _CandidateSheet({required this.songId});

  final int songId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final candidates = ref.watch(metadataCandidatesProvider(songId));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      builder: (context, scrollController) {
        return SafeArea(
          child: ListView(
            controller: scrollController,
            children: [
              const SectionHeader(
                title: 'Online metadata',
                subtitle: 'Choose a match, then save the file',
              ),
              candidates.when(
                loading: () => const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (error, _) => EmptyState(
                  compact: true,
                  icon: Icons.error_outline_rounded,
                  title: 'Lookup failed',
                  message: '$error',
                ),
                data: (list) => list.isEmpty
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.search_off_rounded,
                        title: 'No matches found',
                        message: 'Check the provider list in Settings → Tags.',
                      )
                    : Column(
                        children: [
                          for (final candidate in list)
                            ListTile(
                              leading: const Icon(Icons.cloud_done_rounded),
                              title: Text(candidate.title, maxLines: 1),
                              subtitle: Text(
                                '${candidate.artist}\n'
                                '${candidate.album ?? 'Unknown album'}'
                                '${candidate.year == null ? '' : ' · ${candidate.year}'}'
                                ' · ${candidate.source}',
                              ),
                              isThreeLine: true,
                              onTap: () => Navigator.pop(
                                context,
                                <MetadataCandidate>[candidate],
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

