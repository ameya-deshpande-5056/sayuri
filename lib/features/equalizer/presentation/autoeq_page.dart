import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/settings_controller.dart';
import '../../../core/widgets/common.dart';
import '../data/autoeq.dart';
import '../data/equalizer.dart';

/// A searchable AutoEq catalogue with a frequency-response curve.
class AutoEqPage extends ConsumerStatefulWidget {
  const AutoEqPage({super.key});

  @override
  ConsumerState<AutoEqPage> createState() => _AutoEqPageState();
}

class _AutoEqPageState extends ConsumerState<AutoEqPage> {
  String _query = '';
  AutoEqProfile? _preview;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final controller = ref.read(settingsProvider.notifier);
    final profiles = builtInAutoEqProfiles.where((profile) {
      final query = _query.trim().toLowerCase();
      if (query.isEmpty) return true;
      return profile.name.toLowerCase().contains(query) ||
          (profile.brand ?? '').toLowerCase().contains(query);
    }).toList();
    final selected = _preview ??
        _find(settings.autoEqProfileId) ??
        (profiles.isEmpty ? null : profiles.first);

    return Scaffold(
      appBar: AppBar(
        title: const Text('AutoEq'),
        actions: [
          IconButton(
            tooltip: 'Import a profile',
            onPressed: () => _import(context, controller),
            icon: const Icon(Icons.file_open_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search_rounded),
                hintText: 'Search headphones and IEMs',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(16)),
                ),
              ),
              onChanged: (value) => setState(() => _query = value),
            ),
          ),
          if (selected != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        selected.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${selected.brand ?? 'Sayuri'} · '
                        '${selected.filters.length} filters · preamp '
                        '${selected.preampDb.toStringAsFixed(1)} dB',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 180,
                        child: CustomPaint(
                          painter: _CurvePainter(profile: selected),
                          size: const Size(double.infinity, 180),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () {
                                final bands = EqBandCount.fromBands(
                                  settings.equalizerBands,
                                );
                                final gains = selected
                                    .graphicGains(EqBands.forCount(bands));
                                controller.update(
                                  (s) => s.copyWith(
                                    autoEqProfileId: selected.id,
                                    equalizerEnabled: true,
                                    equalizerPreset: 'autoeq',
                                    equalizerGains: [
                                      ...gains,
                                      ...List<double>.filled(32 - bands.bands, 0),
                                    ].take(32).toList(),
                                    preampDb: selected.preampDb,
                                  ),
                                );
                              },
                              icon: const Icon(Icons.check_rounded),
                              label: const Text('Apply profile'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          const SectionHeader(
            title: 'Catalogue',
            subtitle: 'Neutral starting curves written for Sayuri',
          ),
          RadioGroup<String>(
            groupValue: selected?.id,
            onChanged: (value) {
              for (final profile in profiles) {
                if (profile.id == value) {
                  setState(() => _preview = profile);
                  break;
                }
              }
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final profile in profiles)
                  RadioListTile<String>(
                    value: profile.id,
                    title: Text(profile.name),
                    subtitle: Text(profile.brand ?? 'Sayuri'),
                  ),
              ],
            ),
          ),
          if (profiles.isEmpty)
            const EmptyState(
              compact: true,
              icon: Icons.hearing_disabled_rounded,
              title: 'No matching profiles',
              message: 'Import a ParametricEQ.txt file to add your own.',
            ),
        ],
      ),
    );
  }

  static AutoEqProfile? _find(String? id) {
    if (id == null) return null;
    for (final profile in builtInAutoEqProfiles) {
      if (profile.id == id) return profile;
    }
    return null;
  }

  Future<void> _import(BuildContext context, SettingsController controller) async {
    final text = TextEditingController();
    final raw = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Import AutoEq profile'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: text,
            maxLines: 10,
            decoration: const InputDecoration(
              hintText: 'Paste an EQ APO / AutoEq parametric profile',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, text.text),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (raw == null || raw.trim().isEmpty) return;
    final parsed = AutoEqParser.parse(raw, name: 'Imported profile');
    if (!context.mounted) return;
    if (parsed.profile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            parsed.warnings.isEmpty
                ? 'No parametric filters were found in that text.'
                : parsed.warnings.first,
          ),
        ),
      );
      return;
    }
    final profile = parsed.profile!;
    final settings = ref.read(settingsProvider);
    final bands = EqBandCount.fromBands(settings.equalizerBands);
    final gains = profile.graphicGains(EqBands.forCount(bands));
    controller.update(
      (s) => s.copyWith(
        autoEqProfileId: profile.id,
        equalizerEnabled: true,
        equalizerPreset: 'autoeq',
        equalizerGains: [
          ...gains,
          ...List<double>.filled(32 - bands.bands, 0),
        ].take(32).toList(),
        preampDb: parsed.preamp ?? profile.preampDb,
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported ${profile.filters.length} filters')),
      );
    }
  }
}

class _CurvePainter extends CustomPainter {
  _CurvePainter({required this.profile});

  final AutoEqProfile profile;

  static const _minHz = 20.0;
  static const _maxHz = 20000.0;
  static const _maxDb = 12.0;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = const Color(0x33888888)
      ..strokeWidth = 1;
    for (var db = -12.0; db <= 12; db += 6) {
      final y = size.height / 2 - (db / _maxDb) * (size.height / 2);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (final hz in [100.0, 1000.0, 10000.0]) {
      final x = _xFor(hz, size.width);
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    final curve = Path();
    final points = <Offset>[];
    for (var i = 0; i <= 160; i++) {
      final hz = _minHz * math.pow(_maxHz / _minHz, i / 160).toDouble();
      final db = profile.responseDb(hz);
      final x = _xFor(hz, size.width);
      final y = size.height / 2 - (db.clamp(-_maxDb, _maxDb) / _maxDb) * (size.height / 2);
      points.add(Offset(x, y));
    }
    curve.moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      curve.lineTo(point.dx, point.dy);
    }
    final fill = Path.from(curve)
      ..lineTo(size.width, size.height / 2)
      ..lineTo(0, size.height / 2)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = const Color(0x339088FF),
    );
    canvas.drawPath(
      curve,
      Paint()
        ..color = const Color(0xFF9088FF)
        ..strokeWidth = 2.4
        ..style = PaintingStyle.stroke,
    );
  }

  double _xFor(double hz, double width) {
    final ratio = math.log(hz / _minHz) / math.log(_maxHz / _minHz);
    return ratio.clamp(0.0, 1.0) * width;
  }

  @override
  bool shouldRepaint(covariant _CurvePainter oldDelegate) =>
      oldDelegate.profile.id != profile.id;
}
