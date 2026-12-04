import Cocoa
import FlutterMacOS
import MediaPlayer

/// macOS now-playing surface: the media keys, the Control Centre / menu bar
/// Now Playing panel and the WidgetKit snapshot.
///
/// Like the iOS and Android bridges this class never decodes audio. It receives
/// state from the single Dart `PlayerController` on `com.sayuri/now-playing`,
/// and sends transport taps back on the same channel.
final class SayuriNowPlayingBridge {
  private let channel: FlutterMethodChannel
  private var observer: NSObjectProtocol?
  private var commandTokens: [(MPRemoteCommand, Any)] = []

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
    registerRemoteCommands()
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
    for (command, token) in commandTokens {
      command.removeTarget(token)
    }
    if let observer = observer {
      NotificationCenter.default.removeObserver(observer)
    }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }

  /// Forwards a widget transport tap. Returns false for URLs this bridge does
  /// not own so AppKit keeps handling its own schemes.
  @discardableResult
  func handle(url: URL) -> Bool {
    guard let action = SayuriNowPlaying.action(from: url) else { return false }
    send(action)
    return true
  }

  private func apply(_ payload: [String: Any]) {
    let title = payload["title"] as? String ?? ""
    guard !title.isEmpty else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      SayuriNowPlaying.clear()
      return
    }
    let artist = payload["artist"] as? String ?? ""
    let album = payload["album"] as? String ?? ""
    let durationMs = payload["durationMs"] as? Int ?? 0
    let positionMs = payload["positionMs"] as? Int ?? 0
    let playing = payload["playing"] as? Bool ?? false

    var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
    info[MPMediaItemPropertyTitle] = title
    info[MPMediaItemPropertyArtist] = artist
    info[MPMediaItemPropertyAlbumTitle] = album
    info[MPMediaItemPropertyPlaybackDuration] = Double(durationMs) / 1000.0
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = Double(positionMs) / 1000.0
    info[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    MPNowPlayingInfoCenter.default().playbackState = playing ? .playing : .paused

    let snapshot = SayuriNowPlaying.Snapshot(
      title: title,
      artist: artist,
      album: album,
      playing: playing,
      durationMs: durationMs,
      positionMs: positionMs,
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

  private func registerRemoteCommands() {
    let center = MPRemoteCommandCenter.shared()

    func bind(_ command: MPRemoteCommand, _ action: String) {
      command.isEnabled = true
      let token = command.addTarget { [weak self] _ in
        self?.send(action)
        return .success
      }
      commandTokens.append((command, token))
    }

    bind(center.playCommand, "play")
    bind(center.pauseCommand, "pause")
    bind(center.togglePlayPauseCommand, "toggle")
    bind(center.nextTrackCommand, "next")
    bind(center.previousTrackCommand, "previous")

    center.changePlaybackPositionCommand.isEnabled = true
    let seekToken = center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let position = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self?.send("seek", position.positionTime * 1000.0)
      return .success
    }
    commandTokens.append((center.changePlaybackPositionCommand, seekToken))
  }

  private func send(_ action: String, _ argument: Any? = nil) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod(
        "command",
        arguments: ["action": action, "argument": argument ?? NSNull()]
      )
    }
  }
}
