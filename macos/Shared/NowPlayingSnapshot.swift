import Foundation

#if canImport(WidgetKit)
import WidgetKit
#endif

/// The now-playing record shared between the app and its WidgetKit extension.
///
/// A widget extension runs in its own process, so it cannot read the Flutter
/// player. The app writes this record (and a copy of the cover) into the App
/// Group container and asks WidgetKit to reload its timelines; the widget only
/// reads. Nothing here decodes audio: the Flutter player stays the one playback
/// path.
///
/// The App Group has to be provisioned for the owner's Apple account. An
/// unsigned or ad-hoc build falls back to the app's own container, where the
/// widget cannot see it and shows its empty state — playback is never affected.
enum SayuriNowPlaying {
  static let appGroup = "group.com.sayuri.sayuri"
  /// URL scheme the widget transport buttons open.
  static let widgetScheme = "sayuri"
  private static let recordKey = "sayuri.nowPlaying"
  private static let artworkPrefix = "now-playing-"

  struct Snapshot: Codable, Equatable {
    var title: String
    var artist: String
    var album: String
    var playing: Bool
    var durationMs: Int
    var positionMs: Int
    var artworkFile: String?
    var canSkipNext: Bool
    var canSkipPrevious: Bool
    var updatedAt: Double

    static let idle = Snapshot(
      title: "",
      artist: "",
      album: "",
      playing: false,
      durationMs: 0,
      positionMs: 0,
      artworkFile: nil,
      canSkipNext: false,
      canSkipPrevious: false,
      updatedAt: 0
    )

    var hasTrack: Bool { !title.isEmpty }
  }

  static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

  /// The App Group container, or the app's own Application Support directory
  /// when the entitlement is unavailable (unsigned builds, CI).
  static var containerURL: URL? {
    if let url = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroup
    ) {
      return url
    }
    guard var url = FileManager.default.urls(
      for: .applicationSupportDirectory,
      in: .userDomainMask
    ).first else { return nil }
    url.appendPathComponent("SayuriWidget", isDirectory: true)
    try? FileManager.default.createDirectory(
      at: url,
      withIntermediateDirectories: true
    )
    return url
  }

  static func load() -> Snapshot {
    guard
      let data = defaults?.data(forKey: recordKey),
      let snapshot = try? JSONDecoder().decode(Snapshot.self, from: data)
    else { return .idle }
    return snapshot
  }

  static func artworkURL(_ snapshot: Snapshot) -> URL? {
    guard let name = snapshot.artworkFile, let container = containerURL else {
      return nil
    }
    return container.appendingPathComponent(name)
  }

  /// Writes a new snapshot and refreshes the widget. Called from the player
  /// bridge only, on the main thread.
  static func save(_ snapshot: Snapshot, artworkPath: String) {
    var snapshot = snapshot
    snapshot.updatedAt = Date().timeIntervalSince1970
    snapshot.artworkFile = copyArtwork(from: artworkPath)
    if let data = try? JSONEncoder().encode(snapshot) {
      defaults?.set(data, forKey: recordKey)
    }
    reloadWidgets()
  }

  static func clear() {
    defaults?.removeObject(forKey: recordKey)
    if let container = containerURL,
       let files = try? FileManager.default.contentsOfDirectory(
         at: container,
         includingPropertiesForKeys: nil
       ) {
      for file in files where file.lastPathComponent.hasPrefix(artworkPrefix) {
        try? FileManager.default.removeItem(at: file)
      }
    }
    reloadWidgets()
  }

  /// Copies the cover into the shared container under a fresh name.
  ///
  /// WidgetKit caches images by URL, so a reused filename would keep showing
  /// the previous cover; sweeping the old copies keeps the container small.
  private static func copyArtwork(from path: String) -> String? {
    guard
      !path.isEmpty,
      let container = containerURL,
      let data = try? Data(contentsOf: URL(fileURLWithPath: path))
    else { return nil }
    let name = "\(artworkPrefix)\(Int(Date().timeIntervalSince1970 * 1000)).img"
    do {
      try data.write(to: container.appendingPathComponent(name), options: .atomic)
    } catch {
      return nil
    }
    if let files = try? FileManager.default.contentsOfDirectory(
      at: container,
      includingPropertiesForKeys: nil
    ) {
      for file in files
      where file.lastPathComponent.hasPrefix(artworkPrefix)
        && file.lastPathComponent != name {
        try? FileManager.default.removeItem(at: file)
      }
    }
    return name
  }

  static func reloadWidgets() {
    #if canImport(WidgetKit)
    if #available(iOS 14.0, macOS 11.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
    #endif
  }

  /// Maps a widget transport button's URL onto a player command.
  static func action(from url: URL) -> String? {
    guard url.scheme == widgetScheme else { return nil }
    guard let host = url.host else { return nil }
    switch host {
    case "play", "pause", "toggle", "next", "previous":
      return host
    default:
      return nil
    }
  }
}

extension Notification.Name {
  /// Posted by the URL handler; the bridge forwards the command to Dart.
  static let sayuriWidgetCommand = Notification.Name("sayuri.widget.command")
}
