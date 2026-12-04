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

struct SayuriWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let entry: SayuriWidgetEntry

  private var snapshot: SayuriNowPlaying.Snapshot { entry.snapshot }

  var body: some View {
    content
      .sayuriWidgetBackground()
  }

  @ViewBuilder
  private var content: some View {
    if !snapshot.hasTrack {
      idle
    } else if family == .systemMedium {
      medium
    } else {
      compact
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

  private var compact: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack(spacing: 10) {
        artworkView(size: 52)
        VStack(alignment: .leading, spacing: 2) {
          Text(snapshot.title)
            .font(.headline)
            .lineLimit(1)
          Text(snapshot.artist)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
      }
      transport
      Text(timeLabel)
        .font(.caption2)
        .foregroundStyle(.secondary)
    }
    .widgetURL(URL(string: "\(SayuriNowPlaying.widgetScheme)://open"))
  }

  private var medium: some View {
    HStack(spacing: 12) {
      artworkView(size: 80)
      VStack(alignment: .leading, spacing: 4) {
        Text(snapshot.title)
          .font(.headline)
          .lineLimit(1)
        Text(snapshot.artist)
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .lineLimit(1)
        if !snapshot.album.isEmpty {
          Text(snapshot.album)
            .font(.caption)
            .foregroundStyle(.secondary)
            .lineLimit(1)
        }
        Spacer(minLength: 0)
        transport
      }
      Spacer(minLength: 0)
    }
  }

  @ViewBuilder
  private func artworkView(size: CGFloat) -> some View {
    if let artwork = entry.artwork {
      Image(uiImage: artwork)
        .resizable()
        .aspectRatio(contentMode: .fill)
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    } else {
      RoundedRectangle(cornerRadius: 8, style: .continuous)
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
      SayuriWidgetView(entry: entry)
    }
    .configurationDisplayName("Now playing")
    .description("The current track, its cover and the transport controls.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

private extension View {
  @ViewBuilder
  func sayuriWidgetBackground() -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      self.containerBackground(for: .widget) {
        Color(uiColor: .secondarySystemBackground)
      }
    } else {
      self
        .padding(12)
        .background(Color(uiColor: .secondarySystemBackground))
    }
  }
}
