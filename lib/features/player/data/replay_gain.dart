import 'dart:math' as math;

import '../../../core/settings/app_settings.dart';
import '../../../core/models/models.dart';

/// ReplayGain maths, kept separate from the player so it can be unit tested.
class ReplayGain {
  const ReplayGain._();

  /// The gain applied to a track, in dB.
  ///
  /// Returns `null` when ReplayGain is disabled or the required tag is missing,
  /// so the caller leaves the volume untouched.
  static double? gainDb(
    Song song, {
    required ReplayGainMode mode,
    required double preampDb,
  }) {
    if (mode == ReplayGainMode.off) return null;
    final tag = mode == ReplayGainMode.album
        ? (song.replayGainAlbum ?? song.replayGainTrack)
        : song.replayGainTrack;
    if (tag == null) return null;
    return tag + preampDb;
  }

  /// Converts a decibel offset into a linear multiplier.
  static double dbToLinear(double db) => math.pow(10, db / 20).toDouble();

  /// Linear volume for a track, clamped to a sane range so a hostile tag can
  /// never blow out the audio or mute it completely.
  static double volumeFor(
    Song song, {
    required ReplayGainMode mode,
    required double preampDb,
    required double volume,
  }) {
    final gain = gainDb(song, mode: mode, preampDb: preampDb);
    if (gain == null) return volume.clamp(0.0, 1.0);
    final linear = dbToLinear(gain);
    return (volume * linear).clamp(0.0, 1.0);
  }

  /// True when applying the gain would push a full-scale signal above 0 dBFS.
  static bool wouldClip(Song song, {required ReplayGainMode mode, required double preampDb}) {
    final gain = gainDb(song, mode: mode, preampDb: preampDb);
    return gain != null && gain > 0;
  }
}
