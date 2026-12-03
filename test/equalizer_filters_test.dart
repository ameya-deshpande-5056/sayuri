import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/features/player/data/equalizer_filters.dart';

void main() {
  const frequencies10 = [
    31.0, 63.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0,
  ];

  EqualizerConfig bands(List<double> gains) => EqualizerConfig(
        enabled: true,
        frequencies: frequencies10,
        gains: gains,
      );

  test('a disabled equalizer produces no filter graph', () {
    expect(
      const EqualizerConfig(frequencies: frequencies10, gains: [6, 6]).filterGraph,
      isNull,
    );
  });

  test('flat gains are omitted from the graph', () {
    expect(bands(List<double>.filled(10, 0)).filterGraph, isNull);
    expect(bands(const [3]).filterGraph, contains('equalizer=f=31.0'));
  });

  test('a boost renders an equalizer filter at its centre frequency', () {
    final graph = bands(const [3, 0, 0, 0, 0, 0, 0, 0, 0, 0]).filterGraph!;
    expect(graph, startsWith('lavfi=['));
    expect(graph, contains('equalizer=f=31.0:width_type=o:width=1.00:g=3.00'));
    expect(graph, endsWith(']'));
  });

  test('a cut keeps its negative gain', () {
    final graph = bands(const [0, 0, 0, 0, 0, -4.5, 0, 0, 0, 0]).filterGraph!;
    expect(graph, contains('f=1000.0'));
    expect(graph, contains('g=-4.50'));
  });

  test('gains are clamped to the 12 dB headroom', () {
    final graph = bands(const [30, 0, 0, 0, 0, 0, 0, 0, 0, 0]).filterGraph!;
    expect(graph, contains('g=12.00'));
    expect(graph, isNot(contains('g=30')));
  });

  test('band width tightens as the band count grows', () {
    final sixteen = EqualizerConfig(
      enabled: true,
      frequencies: List<double>.generate(16, (i) => 25.0 * i + 25),
      gains: List<double>.filled(16, 2),
    ).filterGraph!;
    expect(sixteen, contains('width=0.67'));

    final thirtyTwo = EqualizerConfig(
      enabled: true,
      frequencies: List<double>.generate(32, (i) => 20.0 * i + 20),
      gains: List<double>.filled(32, 2),
    ).filterGraph!;
    expect(thirtyTwo, contains('width=0.33'));
  });

  test('bass boost becomes a low shelf around 120 Hz', () {
    const config = EqualizerConfig(bassBoostDb: 6);
    expect(config.filterGraph, contains('lowshelf=f=120:width_type=o:width=2:g=6.00'));
  });

  test('virtualizer maps its strength onto a stereo widener', () {
    const quiet = EqualizerConfig(virtualizerStrength: 0.5);
    expect(quiet.filterGraph, contains('stereowiden=delay=20'));
    expect(quiet.filterGraph, contains('crossfeed=0.25'));
  });

  test('preamp becomes a linear gain stage', () {
    const config = EqualizerConfig(preampDb: -6);
    // -6 dB is roughly 0.5012 linear.
    expect(config.filterGraph, contains('volume=volume=0.5012'));
  });

  test('pitch shifting keeps the tone controls in the same chain', () {
    const config = EqualizerConfig(bassBoostDb: 3);
    final chain = config.audioFilterChain(rate: 1.25, pitch: 0.9)!;
    expect(chain, contains('lowshelf'));
    expect(chain, contains('scaletempo:scale=1.38888889'));
    expect(chain.indexOf('lowshelf'), lessThan(chain.indexOf('scaletempo')));
  });

  test('rate changes without pitch shift leave the chain alone', () {
    const config = EqualizerConfig(bassBoostDb: 3);
    final chain = config.audioFilterChain(rate: 1.5)!;
    expect(chain, contains('lowshelf'));
    expect(chain, isNot(contains('scaletempo')));
  });

  test('isActive reflects gains, boost and preamp', () {
    expect(const EqualizerConfig().isActive, isFalse);
    expect(bands(const [1]).isActive, isTrue);
    expect(const EqualizerConfig(bassBoostDb: 2).isActive, isTrue);
    expect(const EqualizerConfig(preampDb: -3).isActive, isTrue);
  });
}
