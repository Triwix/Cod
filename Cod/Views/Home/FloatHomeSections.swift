import SwiftUI

/// What's floating now, with its live value and the controls people reach for.
struct ActiveSessionCard: View {
  @EnvironmentObject private var pip: PiPPinController

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        Image(systemName: icon)
          .font(.title3.weight(.medium)).foregroundStyle(Color.codActionBackground)
          .frame(width: 40, height: 40)
          .background(Color.codActionBackground.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 2) {
          Text(title).font(.headline)
          Text(pip.isActive ? "Floating over other apps" : "Opening floating window…")
            .font(.footnote).foregroundStyle(.secondary)
        }
        Spacer(minLength: 0)
        if pip.isActive {
          Text("Live")
            .font(.caption2.weight(.bold)).textCase(.uppercase)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .foregroundStyle(.green).background(.green.opacity(0.15), in: Capsule())
        }
      }
      if let session = pip.toolSession {
        ActiveSessionValue(session: session)
      }
      Text(
        pip.isActive
          ? "Open another app yourself; Cod doesn't switch apps for you. iOS controls the window's size and position."
          : "Keep Cod open while iOS prepares Picture in Picture."
      )
      .font(.footnote).foregroundStyle(.secondary)
      HStack(spacing: 10) {
        if let session = pip.toolSession, session.configuration.kind.showsLiveDate == false {
          ActiveSessionPlayPause(session: session)
        }
        Button("Stop Floating", role: .destructive) { pip.stop() }
          .buttonStyle(CodActionStyle(emphasis: .secondary, compact: true))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 4)
  }

  private var title: String {
    if let session = pip.toolSession { return session.title }
    if pip.videoReference != nil { return "Video" }
    return "Image"
  }

  private var icon: String {
    if let session = pip.toolSession { return session.configuration.kind.icon }
    if pip.videoReference != nil { return "film" }
    return "photo"
  }
}

private struct ActiveSessionValue: View {
  @ObservedObject var session: FloatingToolSession

  var body: some View {
    TimelineView(.periodic(from: .now, by: 0.5)) { _ in
      let snapshot = session.snapshot
      let value = snapshot.rows.isEmpty ? snapshot.value : snapshot.rows.map { "\($0.label) \($0.value)" }.joined(separator: " · ")
      if session.configuration.kind != .teleprompter, !value.isEmpty {
        Text(value)
          .font(snapshot.rows.isEmpty ? .system(.title, design: .rounded).weight(.semibold).monospacedDigit() : .subheadline.monospacedDigit())
          .lineLimit(2).minimumScaleFactor(0.6)
          .accessibilityIdentifier("active-session-value")
      }
    }
  }
}

private struct ActiveSessionPlayPause: View {
  @ObservedObject var session: FloatingToolSession

  var body: some View {
    Button(session.isPlaying ? "Pause" : "Resume") {
      if session.isPlaying { session.pause() } else { session.resume() }
    }
    .buttonStyle(CodActionStyle(compact: true))
    .disabled(session.isUpdatingAlarm)
    .accessibilityIdentifier("active-session-play-pause")
  }
}

/// Recently floated tools; tap to float again, long-press to edit or remove.
struct RecentFloatsStrip: View {
  @ObservedObject var recents: RecentFloats
  @EnvironmentObject private var coordinator: CaptureCoordinator
  @State private var hiddenBefore: CGFloat = 0
  @State private var hiddenAfter: CGFloat = 0

  /// One line has room for a time or a place, not for a whole sentence.
  private static func short(_ detail: String) -> String {
    detail.count > 20 ? detail.prefix(19).trimmingCharacters(in: .whitespaces) + "…" : detail
  }

  var body: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        ForEach(recents.forHome) { item in
          Button {
            coordinator.floatRecent(item.configuration)
          } label: {
            HStack(spacing: 7) {
              Image(systemName: item.configuration.kind.icon)
                .font(.subheadline.weight(.medium)).foregroundStyle(Color.accentColor)
              Text(item.title).fontWeight(.semibold)
              if !item.detail.isEmpty { Text(Self.short(item.detail)).foregroundStyle(.secondary) }
              if item.isStarred { Image(systemName: "star.fill").font(.caption).foregroundStyle(.yellow) }
            }
            .font(.subheadline).lineLimit(1)
            .padding(.horizontal, 12).frame(minHeight: 44)
            .background(Color.codCard, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
          }
          .buttonStyle(.plain)
          .disabled(coordinator.isWorking)
          .accessibilityLabel("Float \(item.title) again" + (item.detail.isEmpty ? "" : ", \(item.detail)"))
          .accessibilityIdentifier("recent-\(item.configuration.kind.rawValue)")
          .contextMenu {
            if item.configuration.kind != .document {
              Button("Edit Before Floating", systemImage: "slider.horizontal.3") {
                coordinator.route = .init(kind: .editor(item.configuration))
              }
            }
            Button(item.isStarred ? "Unstar" : "Star", systemImage: item.isStarred ? "star.slash" : "star") {
              recents.toggleStar(item.id)
            }
            Button("Remove from Recents", systemImage: "minus.circle", role: .destructive) {
              recents.remove(item)
            }
          }
        }
      }
      .padding(.vertical, 2)
      .modifier(ScrolledEdges(start: $hiddenBefore, end: $hiddenAfter))
    }
    .mask {
      HStack(spacing: 0) {
        fade(hiddenBefore, from: .leading)
        Color.black
        fade(hiddenAfter, from: .trailing)
      }
    }
  }

  /// Softens an edge only while something is scrolled past it.
  private func fade(_ hidden: CGFloat, from edge: UnitPoint) -> some View {
    LinearGradient(
      colors: [.black.opacity(1 - hidden), .black], startPoint: edge, endPoint: edge == .leading ? .trailing : .leading)
      .frame(width: 36)
  }
}

/// How much of a row is scrolled past each end, from 0 (none) to 1.
private struct ScrolledEdges: ViewModifier {
  @Binding var start: CGFloat
  @Binding var end: CGFloat

  func body(content: Content) -> some View {
    content.background {
      GeometryReader { space in
        let shown = space.bounds(of: .scrollView) ?? CGRect(origin: .zero, size: space.size)
        let before = min(1, max(0, shown.minX / 24)), after = min(1, max(0, (space.size.width - shown.maxX) / 24))
        Color.clear
          .onChange(of: before, initial: true) { start = before }
          .onChange(of: after, initial: true) { end = after }
      }
    }
  }
}

/// How to turn on and use the Safari extension.
struct SafariVideoGuide: View {
  var body: some View {
    CodList {
      Section {
        Label("Float web videos from Safari", systemImage: "safari").font(.title3.weight(.semibold))
        Text("Cod's Safari extension adds a Float button to videos on web pages. Tap it and the video plays in Picture in Picture over other apps.")
          .foregroundStyle(.secondary)
      }
      Section {
        step(1, "Open iPhone **Settings → Apps → Safari → Extensions**.")
        step(2, "Turn on **Float Video with Cod**, then allow it on **All Websites** or the sites you choose.")
        step(3, "In Safari, open a page with a video and tap **Float** on the video.")
      } header: {
        Text("Turn it on once")
      } footer: {
        Text("No Float button? Tap the extensions button in Safari's address bar, choose Float Video with Cod, then Float video on this page.")
      }
      Section {
        Text("Safari runs the floating video, so it keeps playing with the page's own sound and controls. Some sites don't allow Picture in Picture.")
        Text("Have a YouTube or web link instead? **Video from a Link** on the Float tab opens the page here in Cod.")
        Text("The extension doesn't read, store or send anything from the pages you visit.")
          .font(.footnote).foregroundStyle(.secondary)
      } header: { Text("Good to know") }
    }
    .codFormStyle()
    .navigationTitle("Safari Video")
    .navigationBarTitleDisplayMode(.inline)
  }

  private func step(_ number: Int, _ text: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Text("\(number)").font(.caption.weight(.medium)).monospacedDigit().foregroundStyle(.secondary)
        .frame(minWidth: 24, minHeight: 24).accessibilityHidden(true)
      Text(.init(text)).font(.subheadline)
    }
  }
}
