import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var nowPlaying: SayuriNowPlayingBridge?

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

    super.awakeFromNib()
  }
}
