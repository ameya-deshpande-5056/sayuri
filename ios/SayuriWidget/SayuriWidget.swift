import SwiftUI
import UIKit
import WidgetKit

/// The WidgetKit home-screen / Lock Screen widget for the current track.
///
/// WidgetKit runs this in the extension's own process, so everything it shows
/// comes from the snapshot the app wrote into the App Group container. The
/// transport buttons are Links that open Sayuri with a `sayuri://` command; the
/// app forwards it to the one Flutter player.
struct SayuriWidgetEntry: TimelineEntry {
  let date: Date
  let snapshot: SayuriNowPlaying.Snapshot
  let artwork: UIImage?
}

struct SayuriWidgetProvider: TimelineProvider {
  func placeholder(in context: Context) -> SayuriWidgetEntry {
    SayuriWidgetEntry(date: Date(), snapshot: placeholderSnapshot, artwork: nil)
  }

  func getSnapshot(
    in context: Context,
    completion: @escaping (SayuriWidgetEntry) -> Void
  ) {
    completion(context.isPreview ? placeholder(in: context) : currentEntry())
  }

  func getTimeline(
    in context: Context,
    completion: @escaping (Timeline<SayuriWidgetEntry>) -> Void
  ) {
    // The app reloads the timeline on every player change, so this periodic
    // entry only stops the elapsed label drifting while nothing plays.
    let refresh = Date().addingTimeInterval(15 * 60)
    completion(Timeline(entries: [currentEntry()], policy: .after(refresh)))
  }

  private var placeholderSnapshot: SayuriNowPlaying.Snapshot {
    var snapshot = SayuriNowPlaying.Snapshot.idle
    snapshot.title = "Tonight's music"
    snapshot.artist = "Sayuri"
    snapshot.durationMs = 245_000
    snapshot.positionMs = 42_000
    snapshot.playing = true
    return snapshot
  }

  private func currentEntry() -> SayuriWidgetEntry {
    let snapshot = SayuriNowPlaying.load()
    var artwork: UIImage?
    if let url = SayuriNowPlaying.artworkURL(snapshot) {
      artwork = UIImage(contentsOfFile: url.path)
    }
    return SayuriWidgetEntry(date: Date(), snapshot: snapshot, artwork: artwork)
  }
}

enum SayuriWidgetStyle: String, CaseIterable {
  case textWithImage
  case cardColored
  case md2
  case md3
  case md4
  case md5
  case textOnly
}

struct SayuriWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SayuriWidgetEntry
  var style: SayuriWidgetStyle = .textWithImage

  private var snapshot: SayuriNowPlaying.Snapshot { entry.snapshot }

  var body: some View {
    styledContent
      .widgetURL(URL(string: "\(SayuriNowPlaying.widgetScheme)://open"))
  }

  @ViewBuilder
  private var styledContent: some View {
    if !snapshot.hasTrack {
      idle.sayuriWidgetBackground()
    } else {
      switch style {
      case .cardColored:
        cardColoredView
      case .md2:
        md2View.sayuriWidgetBackground()
      case .md3:
        md3View.sayuriWidgetBackground()
      case .md4:
        md4View.sayuriWidgetBackground()
      case .md5:
        md5View
      case .textOnly:
        textOnlyView.sayuriWidgetBackground()
      case .textWithImage:
        textWithImageView.sayuriWidgetBackground()
      }
    }
  }

  private var idle: some View {
    VStack(alignment: .leading, spacing: 6) {
      Image(systemName: "music.note")
        .font(.title2)
      Text("Nothing playing")
        .font(.headline)
        .lineLimit(1)
      Text("Open Sayuri to start.")
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
  }

  private var textWithImageView: some View {
    VStack(spacing: 8) {
      artworkView(size: family == .systemMedium ? 74 : 58, radius: 4)
      Text(snapshot.title)
        .font(.system(size: 16, weight: .semibold))
        .lineLimit(1)
      Text(snapshot.artist)
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .lineLimit(1)
      transport
    }
  }

  private var textOnlyView: some View {
    VStack(spacing: 6) {
      Text(snapshot.title)
        .font(.system(size: 18, weight: .semibold))
        .lineLimit(2)
        .multilineTextAlignment(.center)
      Text(snapshot.artist)
        .font(.system(size: 13))
        .foregroundStyle(.secondary)
        .lineLimit(1)
      transport
        .padding(.top, 4)
    }
  }

  private var cardColoredView: some View {
    HStack(spacing: 0) {
      artworkView(size: family == .systemMedium ? 110 : 74, radius: 0)
      VStack(alignment: .leading, spacing: 6) {
        Text(snapshot.title)
          .font(.system(size: 14, weight: .bold))
          .foregroundStyle(.white)
          .lineLimit(1)
        Text(snapshot.artist)
          .font(.system(size: 12))
          .foregroundStyle(.white.opacity(0.78))
          .lineLimit(1)
        Spacer(minLength: 0)
        transport
          .foregroundStyle(.white)
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 10)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .background(Color(red: 0.24, green: 0.27, blue: 0.31))
    }
    .sayuriWidgetBackground(color: Color(red: 0.24, green: 0.27, blue: 0.31))
  }

  private var md2View: some View {
    HStack(spacing: 12) {
      artworkView(size: 84, radius: 4)
      VStack(alignment: .leading, spacing: 4) {
        Text(snapshot.title)
          .font(.system(size: 16, weight: .bold))
          .lineLimit(1)
        Text(snapshot.artist)
          .font(.system(size: 12))
          .foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer(minLength: 0)
        HStack(spacing: 12) {
          link("previous", systemImage: "backward.fill", enabled: snapshot.canSkipPrevious)
          link(
            snapshot.playing ? "pause" : "play",
            systemImage: snapshot.playing ? "pause.fill" : "play.fill",
            enabled: true
          )
          .frame(width: 44, height: 44)
          .background(Color.accentColor)
          .foregroundStyle(.white)
          .clipShape(Circle())
          link("next", systemImage: "forward.fill", enabled: snapshot.canSkipNext)
        }
      }
      Spacer(minLength: 0)
    }
  }

  private var md3View: some View {
    VStack(spacing: 8) {
      artworkView(size: family == .systemMedium ? 72 : 68, radius: 999)
      Text(snapshot.title)
        .font(.system(size: 14, weight: .bold))
        .lineLimit(1)
      Text(snapshot.artist)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.secondary)
        .lineLimit(1)
      HStack(spacing: 12) {
        link("previous", systemImage: "backward.fill", enabled: snapshot.canSkipPrevious)
          .frame(width: 34, height: 34)
          .background(.quaternary)
          .clipShape(Circle())
        link(
          snapshot.playing ? "pause" : "play",
          systemImage: snapshot.playing ? "pause.fill" : "play.fill",
          enabled: true
        )
        .frame(maxWidth: .infinity, minHeight: 40, maxHeight: 40)
        .background(Color.accentColor)
        .foregroundStyle(.white)
        .clipShape(Capsule())
        link("next", systemImage: "forward.fill", enabled: snapshot.canSkipNext)
          .frame(width: 34, height: 34)
          .background(.quaternary)
          .clipShape(Circle())
      }
    }
  }

  private var md4View: some View {
    HStack(spacing: 10) {
      artworkView(size: 68, radius: 18)
      VStack(alignment: .leading, spacing: 2) {
        Text(snapshot.title)
          .font(.system(size: 15, weight: .bold))
          .lineLimit(2)
        Text(snapshot.artist)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.secondary)
          .lineLimit(1)
      }
      Spacer(minLength: 0)
      link(
        snapshot.playing ? "pause" : "play",
        systemImage: snapshot.playing ? "pause.fill" : "play.fill",
        enabled: true
      )
      .frame(width: 56, height: 48)
      .background(Color.accentColor)
      .foregroundStyle(.white)
      .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
  }

  private var md5View: some View {
    ZStack(alignment: .bottomLeading) {
      if let artwork = entry.artwork {
        Image(uiImage: artwork)
          .resizable()
          .aspectRatio(contentMode: .fill)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .clipped()
      } else {
        Color.secondary.opacity(0.3)
      }
      Color.black.opacity(0.32)
      VStack(alignment: .leading, spacing: 6) {
        Spacer(minLength: 0)
        Text(snapshot.title)
          .font(.system(size: 15, weight: .semibold))
          .foregroundStyle(.white)
          .lineLimit(1)
        Text(snapshot.artist)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(.white.opacity(0.9))
          .lineLimit(1)
        link(
          snapshot.playing ? "pause" : "play",
          systemImage: snapshot.playing ? "pause.fill" : "play.fill",
          enabled: true
        )
        .frame(maxWidth: .infinity, minHeight: 34, maxHeight: 34)
        .background(Color.accentColor)
        .foregroundStyle(.white)
        .clipShape(Capsule())
      }
      .padding(12)
    }
    .sayuriWidgetBackground(color: .black)
  }

  @ViewBuilder
  private func artworkView(size: CGFloat, radius: CGFloat = 8) -> some View {
    if let artwork = entry.artwork {
      Image(uiImage: artwork)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    } else {
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .fill(.quaternary)
        .frame(width: size, height: size)
        .overlay(
          Image(systemName: "music.note")
            .foregroundStyle(.secondary)
        )
    }
  }

  /// Widget buttons are Links, not Buttons: a widget cannot run playback code,
  /// so a tap opens the app with the command in the URL.
  private var transport: some View {
    HStack(spacing: 18) {
      link("previous", systemImage: "backward.fill", enabled: snapshot.canSkipPrevious)
      link(
        snapshot.playing ? "pause" : "play",
        systemImage: snapshot.playing ? "pause.fill" : "play.fill",
        enabled: true
      )
      link("next", systemImage: "forward.fill", enabled: snapshot.canSkipNext)
    }
    .font(.system(size: 15, weight: .semibold))
  }

  @ViewBuilder
  private func link(_ action: String, systemImage: String, enabled: Bool) -> some View {
    if let url = URL(string: "\(SayuriNowPlaying.widgetScheme)://\(action)") {
      Link(destination: url) {
        Image(systemName: systemImage)
          .frame(width: 26, height: 26)
          .foregroundStyle(enabled ? .primary : .tertiary)
      }
      .disabled(!enabled)
    } else {
      Image(systemName: systemImage)
        .frame(width: 26, height: 26)
        .foregroundStyle(.tertiary)
    }
  }

  private var timeLabel: String {
    "\(elapsedLabel(snapshot.positionMs)) / \(elapsedLabel(snapshot.durationMs))"
  }

  private func elapsedLabel(_ milliseconds: Int) -> String {
    let total = max(0, milliseconds) / 1000
    let minutes = total / 60
    let seconds = total % 60
    return String(format: "%d:%02d", minutes, seconds)
  }
}

struct SayuriWidget: Widget {
  static let kind = "SayuriWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: SayuriWidget.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .textWithImage)
    }
    .configurationDisplayName("Sayuri")
    .description("Text & cover with transport controls.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct SayuriCardColoredWidget: Widget {
  static let kind = "SayuriCardColoredWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .cardColored)
    }
    .configurationDisplayName("Card coloured")
    .description("Split card with cover art and tinted controls.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct SayuriMd2Widget: Widget {
  static let kind = "SayuriMd2Widget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .md2)
    }
    .configurationDisplayName("Classic card")
    .description("Elevated card with circular play button.")
    .supportedFamilies([.systemMedium])
  }
}

struct SayuriMd3Widget: Widget {
  static let kind = "SayuriMd3Widget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .md3)
    }
    .configurationDisplayName("Material You circle")
    .description("Circular cover with pill play button.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct SayuriMd4Widget: Widget {
  static let kind = "SayuriMd4Widget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .md4)
    }
    .configurationDisplayName("Material You compact")
    .description("Rounded cover with squircle play button.")
    .supportedFamilies([.systemMedium])
  }
}

struct SayuriMd5Widget: Widget {
  static let kind = "SayuriMd5Widget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .md5)
    }
    .configurationDisplayName("Material You poster")
    .description("Full-bleed artwork with overlaid controls.")
    .supportedFamilies([.systemSmall])
  }
}

struct SayuriTextOnlyWidget: Widget {
  static let kind = "SayuriTextOnlyWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: SayuriWidgetProvider()) { entry in
      SayuriWidgetView(entry: entry, style: .textOnly)
    }
    .configurationDisplayName("Text only")
    .description("Minimal title, artist and transport controls.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

private extension View {
  @ViewBuilder
  func sayuriWidgetBackground(color: Color? = nil) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      self.containerBackground(for: .widget) {
        color ?? Color(uiColor: .secondarySystemBackground)
      }
    } else {
      self
        .padding(12)
        .background(color ?? Color(uiColor: .secondarySystemBackground))
    }
  }
}
