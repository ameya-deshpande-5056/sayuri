import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// Widget transport buttons open `sayuri://<command>`; the now-playing bridge
  /// listens for this notification and forwards the command to the player.
  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls {
      NotificationCenter.default.post(name: .sayuriWidgetCommand, object: url)
    }
  }
}
