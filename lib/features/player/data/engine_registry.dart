import 'audio_engine.dart';

/// The decoders that are currently alive, so the app can close them all before
/// it exits.
///
/// media_kit installs a Dart FFI wakeup callback with libmpv for every player
/// and only clears it in `Player.dispose()`. On Android the activity owns the
/// Flutter engine: finishing the activity destroys it and shuts the Dart
/// isolate down, which deletes that callback. A player still alive at that
/// moment keeps running, its mpv thread calls the freed callback, and the VM
/// aborts with "Callback invoked after it has been deleted" (media-kit#1477).
/// Every engine therefore registers here, and the exit paths dispose them
/// before the isolate goes away.
class EngineRegistry {
  EngineRegistry._();

  static final Set<AudioEngine> _live = <AudioEngine>{};

  static void register(AudioEngine engine) => _live.add(engine);

  static void forget(AudioEngine engine) => _live.remove(engine);

  /// Disposes every engine that is still registered.
  ///
  /// The set is cleared first so a re-entrant call (the player controller's
  /// own dispose, or a second exit request) does not touch them again. One
  /// engine failing to close must not keep the others open: the process is
  /// leaving either way.
  static Future<void> disposeAll() async {
    final engines = _live.toList(growable: false);
    _live.clear();
    for (final engine in engines) {
      try {
        await engine.dispose();
      } catch (_) {
        // Nothing useful to do while exiting; the other engines still close.
      }
    }
  }
}
