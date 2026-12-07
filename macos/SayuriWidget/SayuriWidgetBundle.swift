import SwiftUI
import WidgetKit

@main
struct SayuriWidgetBundle: WidgetBundle {
  var body: some Widget {
    SayuriWidget()
    SayuriCardColoredWidget()
    SayuriMd2Widget()
    SayuriMd3Widget()
    SayuriMd4Widget()
    SayuriMd5Widget()
    SayuriTextOnlyWidget()
  }
}
