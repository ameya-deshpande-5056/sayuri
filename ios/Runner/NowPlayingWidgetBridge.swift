import Flutter
import Foundation

/// Receives the Flutter player snapshot on `com.sayuri/now-playing` and hands
/// it to the widget store, and sends widget transport taps back to the player.
///
/// Like the Android widget provider this class never decodes audio: the Dart
/// `PlayerController` remains the only playback path.
final class SayuriNowPlayingWidgetBridge {
  private let channel: FlutterMethodChannel
  private var observer: NSObjectProtocol?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.sayuri/now-playing",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.apply(call.arguments as? [String: Any] ?? [:])
      result(nil)
    }
    observer = NotificationCenter.default.addObserver(
      forName: .sayuriWidgetCommand,
      object: nil,
      queue: .main
    ) { [weak self] note in
      guard let url = note.object as? URL else { return }
      self?.handle(url: url)
    }
  }

  deinit {
    if let observer = observer {
      NotificationCenter.default.removeObserver(observer)
    }
  }

  /// Forwards a transport tap. Returns false for URLs this bridge does not own
  /// so the host can keep handling its own schemes.
  @discardableResult
  func handle(url: URL) -> Bool {
    guard let action = SayuriNowPlaying.action(from: url) else { return false }
    channel.invokeMethod("command", arguments: ["action": action])
    return true
  }

  private func apply(_ payload: [String: Any]) {
    let title = payload["title"] as? String ?? ""
    guard !title.isEmpty else {
      SayuriNowPlaying.clear()
      return
    }
    let snapshot = SayuriNowPlaying.Snapshot(
      title: title,
      artist: payload["artist"] as? String ?? "",
      album: payload["album"] as? String ?? "",
      playing: payload["playing"] as? Bool ?? false,
      durationMs: payload["durationMs"] as? Int ?? 0,
      positionMs: payload["positionMs"] as? Int ?? 0,
      artworkFile: nil,
      canSkipNext: payload["canSkipNext"] as? Bool ?? false,
      canSkipPrevious: payload["canSkipPrevious"] as? Bool ?? false,
      updatedAt: 0
    )
    SayuriNowPlaying.save(
      snapshot,
      artworkPath: payload["artworkPath"] as? String ?? ""
    )
  }
}
