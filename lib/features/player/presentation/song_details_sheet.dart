import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/models.dart';
import '../../../core/utils/format.dart';
import '../../../core/widgets/common.dart';
import '../../library/data/song_specs.dart';

/// Shows the Oto-style Song Details bottom sheet with audio specs, file info,
/// and embedded tag metadata.
Future<void> showSongDetailsSheet(BuildContext context, Song song) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => SongDetailsSheet(song: song),
  );
}

class SongDetailsSheet extends ConsumerWidget {
  const SongDetailsSheet({super.key, required this.song});

  final Song song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final probed = ref.watch(songAudioSpecsProvider(song.path)).valueOrNull;
    final extraTags = probed?.extraTags ?? const <String, String>{};
    final replayGainTrack = song.replayGainTrack ?? probed?.replayGainTrack;
    final replayGainAlbum = song.replayGainAlbum ?? probed?.replayGainAlbum;
    final hasLyrics = (probed?.lyrics ?? '').trim().isNotEmpty;

    final codec = normalizeAudioCodec(song, probed);
    final kbps = effectiveBitrateKbps(song, probed);
    final hz = effectiveSampleRateHz(song, probed);
    final channels = song.channels ?? probed?.channels;
    final sizeBytes = song.sizeBytes ??
        (File(song.path).existsSync() ? File(song.path).lengthSync() : null);
    final fileName = song.path.split('/').last;

    final isHiRes = hz != null &&
        hz >= 48000 &&
        const {'FLAC', 'WAV', 'ALAC', 'DSF', 'AIFF'}.contains(codec);

    final rateLabel = hz == null
        ? '—'
        : '${(hz / 1000).toStringAsFixed(hz % 1000 == 0 ? 0 : 1)} kHz';
    final bitrateLabel = kbps == null ? '—' : '$kbps kbps';
    final channelLabel = switch (channels) {
      1 => 'Mono',
      2 => 'Stereo',
      null => '—',
      _ => '$channels ch',
    };

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (context, scrollController) {
        final bottomInset = MediaQuery.paddingOf(context).bottom;
        final isCompact = MediaQuery.sizeOf(context).width < 460;
        final specTiles = [
          _SpecTile(
            value: codec.isEmpty ? '—' : codec,
            label: 'FORMAT',
            accent: true,
          ),
          _SpecTile(value: rateLabel, label: 'SAMPLE RATE'),
          _SpecTile(value: bitrateLabel, label: 'BITRATE'),
          _SpecTile(value: channelLabel, label: 'CHANNELS'),
        ];

        return ListView(
          controller: scrollController,
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + bottomInset),
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AlbumArtwork(
                  path: song.artworkPath,
                  label: song.displayAlbum,
                  size: 64,
                  borderRadius: 14,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      MarqueeText(
                        song.title,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      MarqueeText(
                        '${song.displayArtist} • ${song.displayAlbum}',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (isHiRes) ...[
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.high_quality_rounded,
                        size: 16,
                        color: scheme.onTertiaryContainer,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Hi-Res Audio',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (isCompact) ...[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: specTiles[0]),
                    const SizedBox(width: 8),
                    Expanded(child: specTiles[1]),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: specTiles[2]),
                    const SizedBox(width: 8),
                    Expanded(child: specTiles[3]),
                  ],
                ),
              ),
            ] else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: specTiles[0]),
                    const SizedBox(width: 8),
                    Expanded(child: specTiles[1]),
                    const SizedBox(width: 8),
                    Expanded(child: specTiles[2]),
                    const SizedBox(width: 8),
                    Expanded(child: specTiles[3]),
                  ],
                ),
              ),
            const SizedBox(height: 18),
            Text(
              'FILE',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            _InfoCard(
              children: [
                _FullRow(label: 'File name', value: fileName),
                const Divider(height: 1),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: song.path));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('File path copied')),
                    );
                  },
                  child: _FullRow(
                    label: 'File path (tap to copy)',
                    value: song.path,
                  ),
                ),
                const Divider(height: 1),
                _TwoColRow(
                  leftLabel: 'Size',
                  leftValue: sizeBytes != null && sizeBytes > 0
                      ? formatBytes(sizeBytes)
                      : '—',
                  rightLabel: 'Bitrate',
                  rightValue: bitrateLabel,
                ),
                const Divider(height: 1),
                _TwoColRow(
                  leftLabel: 'Length',
                  leftValue: formatDuration(song.duration),
                  rightLabel: 'Sample rate',
                  rightValue: hz == null ? '—' : '$hz Hz',
                ),
                const Divider(height: 1),
                _TwoColRow(
                  leftLabel: 'Date added',
                  leftValue: formatRelativeDate(song.dateAdded),
                  rightLabel: 'Plays',
                  rightValue: '${song.playCount}',
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'METADATA',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                letterSpacing: 1.5,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 8),
            _InfoCard(
              children: [
                _FullRow(label: 'Title', value: song.title),
                const Divider(height: 1),
                _FullRow(label: 'Artist', value: song.displayArtist),
                const Divider(height: 1),
                _FullRow(label: 'Album', value: song.displayAlbum),
                if (song.albumArtist != null &&
                    song.albumArtist!.trim().isNotEmpty) ...[
                  const Divider(height: 1),
                  _FullRow(label: 'Album artist', value: song.albumArtist!),
                ],
                const Divider(height: 1),
                _TwoColRow(
                  leftLabel: 'Genre',
                  leftValue: song.genre?.trim().isNotEmpty == true
                      ? song.genre!
                      : '—',
                  rightLabel: 'Year',
                  rightValue: song.year != null && song.year! > 0
                      ? '${song.year}'
                      : '—',
                ),
                const Divider(height: 1),
                _TwoColRow(
                  leftLabel: 'Track',
                  leftValue: song.trackNumber != null && song.trackNumber! > 0
                      ? '${song.trackNumber}'
                      : '—',
                  rightLabel: 'Disc',
                  rightValue: song.discNumber != null && song.discNumber! > 0
                      ? '${song.discNumber}'
                      : '—',
                ),
                if (replayGainTrack != null || replayGainAlbum != null) ...[
                  const Divider(height: 1),
                  _TwoColRow(
                    leftLabel: 'ReplayGain (track)',
                    leftValue: replayGainTrack != null
                        ? '${replayGainTrack.toStringAsFixed(2)} dB'
                        : '—',
                    rightLabel: 'ReplayGain (album)',
                    rightValue: replayGainAlbum != null
                        ? '${replayGainAlbum.toStringAsFixed(2)} dB'
                        : '—',
                  ),
                ],
                if (hasLyrics) ...[
                  const Divider(height: 1),
                  const _FullRow(label: 'Lyrics', value: 'Embedded'),
                ],
                for (final entry in extraTags.entries) ...[
                  const Divider(height: 1),
                  _FullRow(label: entry.key, value: entry.value),
                ],
              ],
            ),
          ],
        );
      },
    );
  }
}

class _SpecTile extends StatelessWidget {
  const _SpecTile({
    required this.value,
    required this.label,
    this.accent = false,
  });

  final String value;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: accent ? scheme.primary : scheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              letterSpacing: 0.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }
}

class _FullRow extends StatelessWidget {
  const _FullRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: TextStyle(fontSize: 13.5, color: scheme.onSurface),
          ),
        ],
      ),
    );
  }
}

class _TwoColRow extends StatelessWidget {
  const _TwoColRow({
    required this.leftLabel,
    required this.leftValue,
    required this.rightLabel,
    required this.rightValue,
  });

  final String leftLabel;
  final String leftValue;
  final String rightLabel;
  final String rightValue;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: _FullRow(label: leftLabel, value: leftValue)),
          const VerticalDivider(width: 1),
          Expanded(child: _FullRow(label: rightLabel, value: rightValue)),
        ],
      ),
    );
  }
}
