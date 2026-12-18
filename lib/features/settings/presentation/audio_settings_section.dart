import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/settings/app_settings.dart';
import '../../../core/settings/settings_controller.dart';
import '../../equalizer/data/equalizer.dart';

bool get _isMobilePlatform =>
    !kIsWeb && (Platform.isAndroid || Platform.isIOS);

/// Oto Music's "Audio" sub-settings screen.
class AudioSettingsBody extends ConsumerWidget {
  const AudioSettingsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    Widget groupHeader(String title) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 10),
          child: Text(
            title,
            style: text.labelMedium?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.1,
            ),
          ),
        );

    Widget groupCard(List<Widget> rows) => Container(
          margin: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(24),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: scheme.outlineVariant.withValues(alpha: 0.3),
                  ),
                rows[i],
              ],
            ],
          ),
        );

    final replayGainEnabled = settings.replayGainMode != ReplayGainMode.off;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Audio',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(
            'How tracks crossfade, duck for system sounds, and which engine decodes them.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupHeader('PLAYBACK'),
        groupCard([
          _BarSliderRow(
            title: 'Fade music on play / pause',
            beta: true,
            subtitle: 'Smooth fade in/out instead of cutting abruptly.',
            statusLabel: settings.fadeDurationMs <= 0
                ? 'off'
                : '${settings.fadeDurationMs}ms',
            value: settings.fadeDurationMs.clamp(0, 1000).toDouble(),
            min: 0,
            max: 1000,
            divisions: 20,
            ticks: const ['OFF', '250', '500', '750', '1000'],
            onChanged: (v) => controller.update(
              (s) => s.copyWith(fadeDurationMs: v.round()),
            ),
          ),
          _BarSliderRow(
            title: 'Crossfade',
            beta: true,
            subtitle: 'Overlap the end of one track with the start of the next.',
            statusLabel: settings.crossfadeMs <= 0
                ? 'off'
                : '${(settings.crossfadeMs / 1000).toStringAsFixed(1)}s',
            value: (settings.crossfadeMs / 1000).clamp(0.0, 12.0),
            min: 0,
            max: 12,
            divisions: 24,
            ticks: const ['OFF', '3s', '6s', '9s', '12s'],
            onChanged: (v) => controller.update(
              (s) => s.copyWith(crossfadeMs: (v * 1000).round()),
            ),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Gapless playback',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Remove gaps of silence between the tracks. Might cause playback issues on some devices.',
            ),
            value: settings.gapless,
            onChanged: (v) => controller.update((s) => s.copyWith(gapless: v)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Keep shuffle mode',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              "Shuffle mode won't turn off when playing a new list of songs.",
            ),
            value: settings.keepShuffle,
            onChanged: (v) =>
                controller.update((s) => s.copyWith(keepShuffle: v)),
          ),
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Equalizer',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Tune EQ bands, bass boost, reverb, and virtualizer.',
            ),
            trailing: Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
            onTap: () => context.push('/equalizer'),
          ),
        ]),
        groupHeader('ENGINE'),
        groupCard([
          _ValueTrailingRow(
            title: 'Playback engine',
            subtitle:
                'Select the Enhanced engine for best quality and broadest format support.',
            valueLabel: settings.engine == PlaybackEngine.system
                ? 'System'
                : 'Enhanced',
            onTap: () => showPlaybackEngineSheet(context, ref),
          ),
          _ValueTrailingRow(
            title: 'EQ Band Count',
            subtitle: 'More bands = finer tone control, slightly more CPU.',
            valueLabel: '${settings.equalizerBands} Bands',
            onTap: () => showEqBandCountSheet(context, ref),
          ),
        ]),
        groupHeader('REPLAYGAIN'),
        groupCard([
          _ValueTrailingRow(
            title: 'ReplayGain source mode',
            subtitle: 'Normalize track-to-track loudness.',
            valueLabel: switch (settings.replayGainMode) {
              ReplayGainMode.off => 'None',
              ReplayGainMode.track => 'Track',
              ReplayGainMode.album => 'Album',
            },
            onTap: () => showReplayGainModeSheet(context, ref),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: replayGainEnabled ? 1.0 : 0.45,
            child: ListTile(
              enabled: replayGainEnabled,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              title: const Text(
                'ReplayGain preamp',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: const Text('Set preamp when ReplayGain is enabled'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurfaceVariant,
              ),
              onTap: replayGainEnabled
                  ? () => showReplayGainPreampDialog(context, ref)
                  : null,
            ),
          ),
        ]),
        groupHeader('MISC'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Lower volume on focal loss',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Lower the volume when a system sound is played or a notification is received',
            ),
            value: settings.pauseOnDuck,
            onChanged: (v) =>
                controller.update((s) => s.copyWith(pauseOnDuck: v)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Auto play',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Start playing immediately when a wired headset or bluetooth audio device is plugged in.',
            ),
            value: settings.autoPlayOnHeadset,
            onChanged: (v) =>
                controller.update((s) => s.copyWith(autoPlayOnHeadset: v)),
          ),
        ]),
      ],
    );
  }
}

/// Oto Music's "Playback engine" bottom sheet.
Future<void> showPlaybackEngineSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(settingsProvider).engine;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final text = Theme.of(sheetContext).textTheme;
      Widget optionCard({
        required PlaybackEngine engine,
        required String title,
        required String subtitle,
        required bool enabled,
      }) {
        final selected = current == engine;
        return Opacity(
          opacity: enabled ? 1.0 : 0.45,
          child: Material(
            color: selected
                ? scheme.primary.withValues(alpha: 0.24)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: enabled
                  ? () {
                      ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(engine: engine));
                      Navigator.pop(sheetContext);
                    }
                  : null,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }

      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
                child: Text(
                  'Playback engine',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              optionCard(
                engine: PlaybackEngine.system,
                title: 'System (MediaPlayer)',
                subtitle:
                    "Android's built-in player. Lightweight, but supports fewer formats and no equalizer.",
                enabled: _isMobilePlatform,
              ),
              const SizedBox(height: 8),
              optionCard(
                engine: PlaybackEngine.ffmpeg,
                title: 'Enhanced',
                subtitle:
                    'Best audio quality, with the equalizer, gapless playback, and broad format support.',
                enabled: true,
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Oto Music's "EQ Band Count" bottom sheet (`10 Bands`, `16 Bands`, `32 Bands`).
Future<void> showEqBandCountSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(settingsProvider).equalizerBands;
  const options = <int>[10, 16, 32];
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final text = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
                child: Text(
                  'EQ Band Count',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final bands in options) ...[
                Material(
                  color: bands == current
                      ? scheme.primary.withValues(alpha: 0.24)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      final count = EqBandCount.fromBands(bands);
                      ref.read(settingsProvider.notifier).update((s) {
                        final preset = presetById(s.equalizerPreset);
                        final next = List<double>.of(s.equalizerGains);
                        while (next.length < bands) {
                          next.add(0);
                        }
                        return s.copyWith(
                          equalizerBands: bands,
                          equalizerGains: preset.id == 'custom'
                              ? next.take(32).toList()
                              : [
                                  ...preset.gainsFor(count),
                                  ...List<double>.filled(32 - bands, 0),
                                ].take(32).toList(),
                        );
                      });
                      Navigator.pop(sheetContext);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Text(
                        '$bands Bands',
                        style: text.titleMedium?.copyWith(
                          fontWeight: bands == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Oto Music's "ReplayGain source mode" bottom sheet (`None`, `Track`, `Album`).
Future<void> showReplayGainModeSheet(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(settingsProvider).replayGainMode;
  String labelFor(ReplayGainMode mode) => switch (mode) {
        ReplayGainMode.off => 'None',
        ReplayGainMode.track => 'Track',
        ReplayGainMode.album => 'Album',
      };

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final scheme = Theme.of(sheetContext).colorScheme;
      final text = Theme.of(sheetContext).textTheme;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 0, 6, 16),
                child: Text(
                  'ReplayGain source mode',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final mode in ReplayGainMode.values) ...[
                Material(
                  color: mode == current
                      ? scheme.primary.withValues(alpha: 0.24)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      ref
                          .read(settingsProvider.notifier)
                          .update((s) => s.copyWith(replayGainMode: mode));
                      Navigator.pop(sheetContext);
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 16,
                      ),
                      child: Text(
                        labelFor(mode),
                        style: text.titleMedium?.copyWith(
                          fontWeight: mode == current
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// Oto Music's "ReplayGain preamp" dialog.
Future<void> showReplayGainPreampDialog(
  BuildContext context,
  WidgetRef ref,
) async {
  final current = ref.read(settingsProvider);
  var tagged = current.preampDb.clamp(-15.0, 15.0);
  var untagged = current.replayGainPreampMissingDb.clamp(-15.0, 15.0);

  String fmtDb(double db) =>
      '${db >= 0 ? '+' : ''}${db.toStringAsFixed(1)}dB';

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (context, setState) {
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ReplayGain preamp',
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'With ReplayGain tags',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: tagged,
                        min: -15,
                        max: 15,
                        divisions: 60,
                        onChanged: (v) => setState(() => tagged = v),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        fmtDb(tagged),
                        textAlign: TextAlign.end,
                        style: text.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  'Without ReplayGain tags',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: Slider(
                        value: untagged,
                        min: -15,
                        max: 15,
                        divisions: 60,
                        onChanged: (v) => setState(() => untagged = v),
                      ),
                    ),
                    SizedBox(
                      width: 64,
                      child: Text(
                        fmtDb(untagged),
                        textAlign: TextAlign.end,
                        style: text.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () => Navigator.pop(dialogContext),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          shape: const StadiumBorder(),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        onPressed: () {
                          ref.read(settingsProvider.notifier).update(
                                (s) => s.copyWith(
                                  preampDb: tagged,
                                  replayGainPreampMissingDb: untagged,
                                ),
                              );
                          Navigator.pop(dialogContext);
                        },
                        child: const Text('Save'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ValueTrailingRow extends StatelessWidget {
  const _ValueTrailingRow({
    required this.title,
    required this.subtitle,
    required this.valueLabel,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final String valueLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              valueLabel,
              style: text.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _BarSliderRow extends StatelessWidget {
  const _BarSliderRow({
    required this.title,
    required this.subtitle,
    required this.statusLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.ticks,
    required this.onChanged,
    this.beta = false,
  });

  final String title;
  final String subtitle;
  final String statusLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final List<String> ticks;
  final ValueChanged<double> onChanged;
  final bool beta;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  title,
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (beta) ...[
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'BETA',
                    style: text.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                      color: scheme.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
              const Spacer(),
              Text(
                statusLabel,
                style: text.bodyMedium?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 10),
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 8,
              activeTrackColor: scheme.primary,
              inactiveTrackColor: scheme.surfaceContainerHighest,
              thumbShape: _BarSliderThumbShape(color: scheme.primary),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
            ),
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final tick in ticks)
                  Text(
                    tick,
                    style: text.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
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

class _BarSliderThumbShape extends SliderComponentShape {
  const _BarSliderThumbShape({required this.color});

  final Color color;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(6, 26);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final rect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: center, width: 5, height: 24),
      const Radius.circular(3),
    );
    context.canvas.drawRRect(rect, Paint()..color = color);
  }
}
