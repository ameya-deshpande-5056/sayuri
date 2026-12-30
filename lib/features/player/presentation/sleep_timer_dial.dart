import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../data/player_controller.dart';
import '../data/sleep_timer.dart';

/// Interactive 1–120 minute circular dial matching Oto's `SleepTimerDialView`.
class SleepTimerDial extends StatelessWidget {
  const SleepTimerDial({
    super.key,
    required this.minutes,
    required this.maxMinutes,
    required this.interactive,
    required this.heroText,
    required this.unitText,
    required this.heroFontSize,
    this.onChanged,
  });

  final double minutes;
  final int maxMinutes;
  final bool interactive;
  final String heroText;
  final String unitText;
  final double heroFontSize;
  final ValueChanged<int>? onChanged;

  void _handleTouch(Offset localPosition, Size size) {
    if (!interactive || onChanged == null) return;
    final center = Offset(size.width / 2, size.height / 2);
    final dx = localPosition.dx - center.dx;
    final dy = localPosition.dy - center.dy;
    // 0° at 12 o'clock, clockwise.
    var angle = math.atan2(dy, dx) + math.pi / 2;
    if (angle < 0) angle += math.pi * 2;
    final fraction = (angle / (math.pi * 2)).clamp(0.0, 1.0);
    final next = (fraction * maxMinutes).round().clamp(1, maxMinutes);
    onChanged!(next);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const dialSize = Size(248, 248);

    final increasedMinutes = (minutes.round() + 5).clamp(1, maxMinutes);
    final decreasedMinutes = (minutes.round() - 5).clamp(1, maxMinutes);

    return Semantics(
      label: 'Sleep timer duration',
      value: '$heroText $unitText',
      increasedValue: interactive ? '$increasedMinutes $unitText' : null,
      decreasedValue: interactive ? '$decreasedMinutes $unitText' : null,
      slider: interactive,
      onIncrease: interactive && onChanged != null
          ? () => onChanged!(increasedMinutes)
          : null,
      onDecrease: interactive && onChanged != null
          ? () => onChanged!(decreasedMinutes)
          : null,
      child: SizedBox(
        width: dialSize.width,
        height: dialSize.height,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanDown: (d) => _handleTouch(d.localPosition, dialSize),
          onPanUpdate: (d) => _handleTouch(d.localPosition, dialSize),
          child: Stack(
            alignment: Alignment.center,
            children: [
              CustomPaint(
                size: dialSize,
                painter: _SleepDialPainter(
                  fraction: (minutes / maxMinutes).clamp(0.0, 1.0),
                  trackColor: scheme.surfaceContainerHighest,
                  activeColor: scheme.primary,
                  haloColor: scheme.surfaceContainerLow,
                  innerDotColor: scheme.onPrimary,
                  tickColor: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                  labelColor: scheme.onSurfaceVariant.withValues(alpha: 0.72),
                  showThumb: interactive,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    heroText,
                    style: TextStyle(
                      fontSize: heroFontSize,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.8,
                      height: 1.0,
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    unitText,
                    style: TextStyle(
                      fontSize: 13,
                      letterSpacing: 0.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SleepDialPainter extends CustomPainter {
  _SleepDialPainter({
    required this.fraction,
    required this.trackColor,
    required this.activeColor,
    required this.haloColor,
    required this.innerDotColor,
    required this.tickColor,
    required this.labelColor,
    required this.showThumb,
  });

  final double fraction;
  final Color trackColor;
  final Color activeColor;
  final Color haloColor;
  final Color innerDotColor;
  final Color tickColor;
  final Color labelColor;
  final bool showThumb;

  static const _labels = <(int, String)>[
    (5, '5'),
    (15, '15'),
    (30, '30'),
    (45, '45'),
    (60, '1h'),
    (90, '1h30'),
    (120, '2h'),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    // Oto: min(w, h)/2 - 15dp - 4dp - 1dp
    final radius = math.min(size.width, size.height) / 2 - 20.0;
    const strokeWidth = 14.0;

    final trackPaint = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawCircle(center, radius, trackPaint);

    final sweep = fraction * math.pi * 2;
    if (sweep > 0) {
      final activePaint = Paint()
        ..color = activeColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        sweep,
        false,
        activePaint,
      );
    }

    // Tick marks every 5 minutes (major every 15 minutes).
    for (var m = 5; m <= 120; m += 5) {
      final angle = -math.pi / 2 + (m / 120.0) * math.pi * 2;
      final isMajor = m % 15 == 0;
      final tickLen = isMajor ? 9.0 : 6.0;
      final innerR = radius - strokeWidth / 2 - 5.0;
      final outerR = innerR - tickLen;
      final p1 = Offset(
        center.dx + math.cos(angle) * innerR,
        center.dy + math.sin(angle) * innerR,
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * outerR,
        center.dy + math.sin(angle) * outerR,
      );
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = tickColor
          ..strokeWidth = isMajor ? 2.5 : 2.0
          ..strokeCap = StrokeCap.round,
      );
    }

    // Dial labels at 0.78 * radius.
    final labelR = radius * 0.72;
    for (final (minVal, text) in _labels) {
      final angle = -math.pi / 2 + (minVal / 120.0) * math.pi * 2;
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: labelColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final pos = Offset(
        center.dx + math.cos(angle) * labelR - tp.width / 2,
        center.dy + math.sin(angle) * labelR - tp.height / 2,
      );
      tp.paint(canvas, pos);
    }

    if (showThumb) {
      final thumbAngle = -math.pi / 2 + sweep;
      final thumbCenter = Offset(
        center.dx + math.cos(thumbAngle) * radius,
        center.dy + math.sin(thumbAngle) * radius,
      );
      canvas.drawCircle(thumbCenter, 19.0, Paint()..color = haloColor);
      canvas.drawCircle(thumbCenter, 15.0, Paint()..color = activeColor);
      canvas.drawCircle(thumbCenter, 4.0, Paint()..color = innerDotColor);
    }
  }

  @override
  bool shouldRepaint(covariant _SleepDialPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.activeColor != activeColor ||
      oldDelegate.showThumb != showThumb;
}

/// Stacked 28dp/10dp rounded switch cards + dial sheet for the sleep timer.
class SleepTimerDialSheet extends ConsumerStatefulWidget {
  const SleepTimerDialSheet({super.key});

  @override
  ConsumerState<SleepTimerDialSheet> createState() =>
      _SleepTimerDialSheetState();
}

class _SleepTimerDialSheetState extends ConsumerState<SleepTimerDialSheet> {
  int _selectedMinutes = 15;
  bool _finishTrack = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playerControllerProvider);
    final controller = ref.read(playerControllerProvider.notifier);
    final settings = ref.watch(settingsProvider);
    final fadeEnabled = settings.fadeDurationMs > 0;
    final scheme = Theme.of(context).colorScheme;
    final running = state.sleepRemaining;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Sleep timer', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 10),
            SleepTimerDial(
              minutes: running != null
                  ? (running.inSeconds / 60.0).clamp(0.0, 120.0)
                  : _selectedMinutes.toDouble(),
              maxMinutes: 120,
              interactive: running == null,
              heroText: running != null
                  ? formatCountdown(running)
                  : '$_selectedMinutes',
              unitText: running != null ? 'remaining' : 'min',
              heroFontSize: running != null ? 42 : 58,
              onChanged: (m) => setState(() => _selectedMinutes = m),
            ),
            if (running != null) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _SleepAdjustPill(
                      label: '−5 min',
                      onTap: () {
                        final next = running - const Duration(minutes: 5);
                        if (next <= Duration.zero) {
                          controller.cancelSleepTimer();
                        } else {
                          controller.startSleepTimer(
                            next,
                            finishCurrentTrack: state.sleepFinishesTrack,
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SleepAdjustPill(
                      label: '+5 min',
                      onTap: () => controller.startSleepTimer(
                        running + const Duration(minutes: 5),
                        finishCurrentTrack: state.sleepFinishesTrack,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            _SwitchCard(
              icon: Icons.music_note_rounded,
              title: 'Finish current song',
              subtitle: 'Wait until the active track ends before stopping',
              value: running != null ? state.sleepFinishesTrack : _finishTrack,
              topRadius: 28,
              bottomRadius: 10,
              onChanged: (v) {
                setState(() => _finishTrack = v);
                if (running != null) {
                  controller.startSleepTimer(running, finishCurrentTrack: v);
                }
              },
            ),
            const SizedBox(height: 4),
            _SwitchCard(
              icon: Icons.volume_down_rounded,
              title: 'Fade out',
              subtitle: 'Gradually lower volume before pausing',
              value: fadeEnabled,
              topRadius: 10,
              bottomRadius: 28,
              onChanged: (v) => ref.read(settingsProvider.notifier).update(
                    (s) => s.copyWith(fadeDurationMs: v ? 350 : 0),
                  ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (running != null)
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: () {
                          controller.cancelSleepTimer();
                          Navigator.pop(context);
                        },
                        child: const Text('Cancel timer'),
                      ),
                    ),
                  ),
                if (running != null) const SizedBox(width: 10),
                if (running == null)
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: () {
                          controller.startSleepTimer(
                            Duration(minutes: _selectedMinutes),
                            finishCurrentTrack: _finishTrack,
                          );
                          Navigator.pop(context);
                        },
                        child: Text(
                          'Start · $_selectedMinutes min',
                          style: const TextStyle(fontSize: 15),
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: scheme.secondaryContainer,
                          foregroundColor: scheme.onSecondaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Done', style: TextStyle(fontSize: 15)),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SleepAdjustPill extends StatelessWidget {
  const _SleepAdjustPill({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SwitchCard extends StatelessWidget {
  const _SwitchCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.topRadius,
    required this.bottomRadius,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final double topRadius;
  final double bottomRadius;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(topRadius),
        bottom: Radius.circular(bottomRadius),
      ),
      child: InkWell(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(topRadius),
          bottom: Radius.circular(bottomRadius),
        ),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Switch(value: value, onChanged: onChanged),
            ],
          ),
        ),
      ),
    );
  }
}
