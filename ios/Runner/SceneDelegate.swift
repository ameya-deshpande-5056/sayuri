import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  /// Under the UIScene lifecycle URL opens land here rather than in the app
  /// delegate. The widget bridge listens for this notification and forwards the
  /// transport command to the Flutter player.
  override func scene(
    _ scene: UIScene,
    openURLContexts URLContexts: Set<UIOpenURLContext>
  ) {
    for context in URLContexts {
      NotificationCenter.default.post(
        name: .sayuriWidgetCommand,
        object: context.url
      )
    }
    super.scene(scene, openURLContexts: URLContexts)
  }
}
