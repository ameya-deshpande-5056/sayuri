import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var nowPlaying: SayuriNowPlayingBridge?
  private var bookmarks: SayuriBookmarksBridge?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.setContentSize(NSSize(width: 1200, height: 800))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Media keys, the Now Playing panel and the widget snapshot all hang off
    // this one bridge; it must outlive awakeFromNib, hence the property.
    nowPlaying = SayuriNowPlayingBridge(
      messenger: flutterViewController.engine.binaryMessenger
    )
    bookmarks = SayuriBookmarksBridge(
      messenger: flutterViewController.engine.binaryMessenger
    )

    super.awakeFromNib()
  }
}

/// Persists and restores macOS app-scoped security bookmarks so user-selected
/// library folders remain accessible across restarts under the App Sandbox.
final class SayuriBookmarksBridge {
  private let channel: FlutterMethodChannel
  private let defaultsKey = "sayuri.securityBookmarks"
  private var activeURLs: [String: URL] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.sayuri/macos-bookmarks",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(nil)
        return
      }
      let args = call.arguments as? [String: Any] ?? [:]
      switch call.method {
      case "saveBookmark":
        guard let path = args["path"] as? String, !path.isEmpty else {
          result(false)
          return
        }
        result(self.saveBookmark(for: path))
      case "restoreBookmarks":
        result(self.restoreBookmarks())
      case "removeBookmark":
        guard let path = args["path"] as? String, !path.isEmpty else {
          result(false)
          return
        }
        result(self.removeBookmark(for: path))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  deinit {
    for url in activeURLs.values {
      url.stopAccessingSecurityScopedResource()
    }
    activeURLs.removeAll()
  }

  private func loadStore() -> [String: String] {
    UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: String] ?? [:]
  }

  private func saveStore(_ store: [String: String]) {
    UserDefaults.standard.set(store, forKey: defaultsKey)
  }

  private func saveBookmark(for path: String) -> Bool {
    let url = URL(fileURLWithPath: path)
    do {
      let data = try url.bookmarkData(
        options: .withSecurityScope,
        includingResourceValuesForKeys: nil,
        relativeTo: nil
      )
      var store = loadStore()
      store[path] = data.base64EncodedString()
      saveStore(store)
      if activeURLs[path] == nil && url.startAccessingSecurityScopedResource() {
        activeURLs[path] = url
      }
      return true
    } catch {
      NSLog("Sayuri: failed to create security-scoped bookmark for \(path): \(error)")
      return false
    }
  }

  private func restoreBookmarks() -> [String] {
    var store = loadStore()
    var restored: [String] = []
    var dirty = false
    for (path, encoded) in store {
      guard let data = Data(base64Encoded: encoded) else { continue }
      var isStale = false
      do {
        let url = try URL(
          resolvingBookmarkData: data,
          options: .withSecurityScope,
          relativeTo: nil,
          bookmarkDataIsStale: &isStale
        )
        if url.startAccessingSecurityScopedResource() {
          activeURLs[path]?.stopAccessingSecurityScopedResource()
          activeURLs[path] = url
          restored.append(url.path)
          if isStale, let refreshed = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
          ) {
            store[path] = refreshed.base64EncodedString()
            dirty = true
          }
        }
      } catch {
        NSLog("Sayuri: failed to restore security-scoped bookmark for \(path): \(error)")
      }
    }
    if dirty {
      saveStore(store)
    }
    return restored
  }

  private func removeBookmark(for path: String) -> Bool {
    if let url = activeURLs.removeValue(forKey: path) {
      url.stopAccessingSecurityScopedResource()
    }
    var store = loadStore()
    let existed = store.removeValue(forKey: path) != nil
    if existed {
      saveStore(store)
    }
    return existed
  }
}
