import 'dart:math' as math;

import '../../lyrics/presentation/lyrics_provider_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../player/presentation/player_sheet.dart';

/// Oto Music's "Now playing" sub-settings screen (`C6299`).
class NowPlayingSettingsBody extends ConsumerWidget {
  const NowPlayingSettingsBody({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;

    final currentThemeLabel = nowPlayingThemes
        .firstWhere(
          (t) => t.$1 == settings.nowPlayingTheme,
          orElse: () => nowPlayingThemes.first,
        )
        .$2;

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

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
          child: Text(
            'Now playing',
            style: text.headlineLarge?.copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
          child: Text(
            'How the now-playing screen looks and what controls it shows.',
            style: text.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
        groupCard([
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Now Playing Theme',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  currentThemeLabel,
                  style: text.bodyMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
            onTap: () => showNowPlayingThemePickerDialog(context, ref),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Show song info',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Show song information such as file format, bitrate and frequency in the main player',
            ),
            value: settings.showSongInfo,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(showSongInfo: value)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Show volume slider',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text('Show volume slider in the main player'),
            value: settings.showVolumeSlider,
            onChanged: (value) =>
                controller.update((s) => s.copyWith(showVolumeSlider: value)),
          ),
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Extra controls',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Add previous and forward button in the mini player',
            ),
            value: settings.miniPlayerExtraControls,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(miniPlayerExtraControls: value),
            ),
          ),
        ]),
        groupHeader('LYRICS'),
        groupCard([
          SwitchListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Online lyrics',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Ask LRCLIB, NetEase and Kugou when no .lrc file exists',
            ),
            value: settings.onlineLyricsEnabled,
            onChanged: (value) => controller.update(
              (s) => s.copyWith(onlineLyricsEnabled: value),
            ),
          ),
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            enabled: settings.onlineLyricsEnabled,
            title: const Text(
              'Lyrics providers',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              formatLyricsProvidersSummary(settings.lyricsProviders),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: settings.onlineLyricsEnabled
                ? () => showLyricsProviderPicker(context, ref)
                : null,
          ),
          ListTile(
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
            title: const Text(
              'Lyrics text size',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text('${(settings.lyricsFontScale * 100).round()}%'),
            trailing: SizedBox(
              width: 170,
              child: Slider(
                value: settings.lyricsFontScale.clamp(0.7, 1.6),
                min: 0.7,
                max: 1.6,
                divisions: 18,
                onChanged: (value) => controller.update(
                  (s) => s.copyWith(lyricsFontScale: value),
                ),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// Oto Music's horizontal visual-preview dialog for Now Playing themes.
Future<void> showNowPlayingThemePickerDialog(
  BuildContext context,
  WidgetRef ref,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => Consumer(
      builder: (context, ref, _) {
        final current = ref.watch(settingsProvider).nowPlayingTheme;
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;

        return Dialog(
          backgroundColor: scheme.surfaceContainerHigh,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Now Playing Theme',
                  style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  'Choose how the now-playing screen looks',
                  style: text.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                SizedBox(
                  height: 236,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: nowPlayingThemes.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                    itemBuilder: (context, index) {
                      final entry = nowPlayingThemes[index];
                      final selected = entry.$1 == current;
                      return _ThemePreviewCard(
                        id: entry.$1,
                        label: entry.$2,
                        selected: selected,
                        onTap: () {
                          ref.read(settingsProvider.notifier).update(
                                (s) => s.copyWith(nowPlayingTheme: entry.$1),
                              );
                          Navigator.pop(dialogContext);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 14),
                Center(
                  child: Text(
                    "Animated themes adapt to the album's color palette",
                    textAlign: TextAlign.center,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.id,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isMaterialYou = id == 'materialYou' || id == 'materialYou2';

    return InkWell(
      key: ValueKey('np-theme-$id'),
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(
        width: 108,
        child: Column(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: selected
                      ? Border.all(color: scheme.primary, width: 2)
                      : Border.all(
                          color: scheme.outlineVariant.withValues(alpha: 0.25),
                          width: 1,
                        ),
                  gradient: _previewGradient(id),
                  color: _previewBaseColor(id),
                ),
                clipBehavior: Clip.antiAlias,
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 52,
                      height: 5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                    const SizedBox(height: 5),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (isMaterialYou)
                      SizedBox(
                        height: 6,
                        width: double.infinity,
                        child: CustomPaint(painter: _WavyBarPainter()),
                      )
                    else
                      Container(
                        height: 2,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.55),
                          borderRadius: BorderRadius.circular(1),
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(
                              isMaterialYou ? 4 : 7,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.65),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected ? scheme.primary : scheme.onSurface,
                  ),
            ),
          ],
        ),
      ),
    );
  }

  static Color _previewBaseColor(String id) => switch (id) {
        'default' => const Color(0xFF1B1B1F),
        'colored' || 'glow' || 'materialYou' || 'materialYou2' =>
          const Color(0xFFFF5C8D),
        'editorial' => const Color(0xFF47081C),
        'expressive' => const Color(0xFF3E2D6B),
        _ => const Color(0xFF232229),
      };

  static Gradient? _previewGradient(String id) => switch (id) {
        'gradient' => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF5C8D), Color(0xFF2D121E)],
          ),
        'blur' => const RadialGradient(
            center: Alignment(0, -0.15),
            radius: 0.95,
            colors: [
              Color(0xFFF36B7F),
              Color(0xFF6EA8DF),
              Color(0xFFE5A443),
            ],
          ),
        'gradientBlur' => const RadialGradient(
            center: Alignment(0, -0.2),
            radius: 1.0,
            colors: [
              Color(0xFFF36B7F),
              Color(0xFF6EA8DF),
              Color(0xFF32291C),
            ],
          ),
        'shimmer' => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFF1F1B24),
              Color(0xFFE296B3),
              Color(0xFF28242C),
              Color(0xFFE3AD78),
              Color(0xFF18161C),
            ],
          ),
        'editorialBlur' => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF5D6652), Color(0xFF77715F)],
          ),
        'liquid' => const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4B6CB7), Color(0xFF182848)],
          ),
        'mist' => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF606C88), Color(0xFF3F4C6B)],
          ),
        _ => null,
      };
}

class _WavyBarPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.72)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final path = Path()..moveTo(0, size.height / 2);
    const step = 6.0;
    for (var x = 0.0; x <= size.width; x += step) {
      final y = size.height / 2 + math.sin(x * 0.9) * 2.2;
      path.lineTo(x, y);
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_WavyBarPainter oldDelegate) => false;
}
