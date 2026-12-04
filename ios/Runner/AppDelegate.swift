import AVFoundation
import Flutter
import MediaPlayer
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var mediaSession: SayuriMediaSession?
  private var nowPlayingWidget: SayuriNowPlayingWidgetBridge?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Background audio plus the lock-screen controls both hang off this one
    // session. Decoding still happens in the Flutter player.
    SayuriMediaSession.configureAudioSession()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Under the UIScene lifecycle `window` is nil during didFinishLaunching, so
    // application-level channels are created here from the engine bridge.
    let messenger = engineBridge.applicationRegistrar.messenger()
    mediaSession = SayuriMediaSession(messenger: messenger)
    // WidgetKit renders in its own process, so the app publishes a snapshot
    // through this bridge instead of handing the widget a live player.
    nowPlayingWidget = SayuriNowPlayingWidgetBridge(messenger: messenger)
  }

  /// Transport taps inside the widget arrive as `sayuri://` URLs.
  override func application(
    _ app: UIApplication,
    open url: URL,
    options: [UIApplication.OpenURLOptionsKey: Any] = [:]
  ) -> Bool {
    if nowPlayingWidget?.handle(url: url) == true {
      return true
    }
    return super.application(app, open: url, options: options)
  }
}

/// Renders iOS's Now Playing surface and forwards its transport commands to the
/// single Flutter player.
///
/// Like the Android `PlaybackService`, this class never decodes audio: it
/// receives state from Dart and sends commands back over the same channel, so
/// there is exactly one playback path.
final class SayuriMediaSession {
  private let channel: FlutterMethodChannel
  private var observers: [NSObjectProtocol] = []

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.sayuri/ios-playback",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "state":
        self?.apply(state: call.arguments as? [String: Any] ?? [:])
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    registerRemoteCommands()
    registerInterruptions()
  }

  deinit {
    observers.forEach { NotificationCenter.default.removeObserver($0) }
    MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
  }

  /// Playback category keeps audio running when the screen locks or the app is
  /// backgrounded, which is what makes Sayuri a usable music player on iOS.
  static func configureAudioSession() {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [])
      try session.setActive(true)
    } catch {
      NSLog("Sayuri: could not configure the audio session: \(error)")
    }
  }

  private func apply(state: [String: Any]) {
    let title = state["title"] as? String ?? ""
    guard !title.isEmpty else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      return
    }
    let artist = state["artist"] as? String ?? ""
    let album = state["album"] as? String ?? ""
    let durationMs = state["durationMs"] as? Int ?? 0
    let positionMs = state["positionMs"] as? Int ?? 0
    let playing = state["playing"] as? Bool ?? false

    var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
    info[MPMediaItemPropertyTitle] = title
    info[MPMediaItemPropertyArtist] = artist
    info[MPMediaItemPropertyAlbumTitle] = album
    info[MPMediaItemPropertyPlaybackDuration] = Double(durationMs) / 1000.0
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = Double(positionMs) / 1000.0
    info[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }

  private func registerRemoteCommands() {
    let center = MPRemoteCommandCenter.shared()

    center.playCommand.isEnabled = true
    center.playCommand.addTarget { [weak self] _ in
      self?.send("play")
      return .success
    }
    center.pauseCommand.isEnabled = true
    center.pauseCommand.addTarget { [weak self] _ in
      self?.send("pause")
      return .success
    }
    center.togglePlayPauseCommand.isEnabled = true
    center.togglePlayPauseCommand.addTarget { [weak self] _ in
      self?.send("toggle")
      return .success
    }
    center.nextTrackCommand.isEnabled = true
    center.nextTrackCommand.addTarget { [weak self] _ in
      self?.send("next")
      return .success
    }
    center.previousTrackCommand.isEnabled = true
    center.previousTrackCommand.addTarget { [weak self] _ in
      self?.send("previous")
      return .success
    }
    center.changePlaybackPositionCommand.isEnabled = true
    center.changePlaybackPositionCommand.addTarget { [weak self] event in
      guard let position = event as? MPChangePlaybackPositionCommandEvent else {
        return .commandFailed
      }
      self?.send("seek", position.positionTime * 1000.0)
      return .success
    }
  }

  private func send(_ action: String, _ argument: Any? = nil) {
    DispatchQueue.main.async { [weak self] in
      self?.channel.invokeMethod(
        "command",
        arguments: ["action": action, "argument": argument ?? NSNull()]
      )
    }
  }

  /// Pauses when another app takes the audio session or headphones are
  /// unplugged, matching the Android "pause on duck" behaviour.
  private func registerInterruptions() {
    let center = NotificationCenter.default
    observers.append(
      center.addObserver(
        forName: AVAudioSession.interruptionNotification,
        object: nil,
        queue: .main
      ) { [weak self] note in
        guard
          let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
          let type = AVAudioSession.InterruptionType(rawValue: raw)
        else { return }
        if type == .began {
          self?.send("pause")
        }
      }
    )
    observers.append(
      center.addObserver(
        forName: AVAudioSession.routeChangeNotification,
        object: nil,
        queue: .main
      ) { [weak self] note in
        guard
          let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
          let reason = AVAudioSession.RouteChangeReason(rawValue: raw)
        else { return }
        if reason == .oldDeviceUnavailable {
          self?.send("pause")
        }
      }
    )
  }
}
