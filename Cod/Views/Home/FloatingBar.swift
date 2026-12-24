import SwiftUI

extension View {
  /// Keeps what's floating within reach above the tabs, on every tab.
  /// Also keeps a list's last line clear of the tab bar, which is solid with
  /// Reduce Transparency on.
  func floatingBar() -> some View {
    contentMargins(.bottom, 32, for: .scrollContent)
      .safeAreaInset(edge: .bottom, spacing: 0) { FloatingBar() }
  }
}

/// What's floating now, or the timers still running after their window closed.
/// Tap it for every control.
struct FloatingBar: View {
  @EnvironmentObject private var coordinator: CaptureCoordinator
  @EnvironmentObject private var pip: PiPPinController
  @ObservedObject private var alarms = FloatingTimerAlarms.shared
  @ObservedObject private var visualTimers = FloatingVisualTimers.shared

  private var isFloating: Bool { pip.isActive || pip.status.isBusy }

  var body: some View {
    if isFloating || !alarms.records.isEmpty || !visualTimers.sessions.isEmpty {
      HStack(spacing: 4) {
        Button { coordinator.route = .init(kind: .nowFloating) } label: {
          HStack(spacing: 12) {
            if isFloating { floatingSummary } else { timerSummary }
            Spacer(minLength: 0)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens all controls")
        .accessibilityIdentifier("now-floating")
        if isFloating {
          if let session = pip.toolSession, !session.configuration.kind.showsLiveDate { BarPlayPause(session: session) }
          Button { pip.stop() } label: { BarIcon(name: "xmark") }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Floating")
            .accessibilityIdentifier("bar-stop-floating")
        }
      }
      .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 6)
      .background(.regularMaterial, in: shape)
      .overlay { shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1).allowsHitTesting(false) }
      .shadow(color: .black.opacity(0.12), radius: 10, y: 3)
      .padding(.horizontal, 12).padding(.bottom, 8)
      .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
  }

  private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 18, style: .continuous) }

  @ViewBuilder private var floatingSummary: some View {
    if let session = pip.toolSession {
      BarToolSummary(session: session)
    } else {
      BarThumbnail(image: pip.videoReference?.poster ?? pip.currentImage)
      BarText(
        title: pip.videoReference == nil ? "Picture" : "Video",
        detail: pip.isActive ? "Floating" : "Opening…")
    }
  }

  private var timerSummary: some View {
    let count = alarms.records.count + visualTimers.sessions.count
    return Group {
      Image(systemName: "timer").font(.title3.weight(.medium)).foregroundStyle(Color.accentColor).frame(width: 64, height: 36)
      if count == 1, let record = alarms.records.first {
        BarText(title: "Timer alarm", detail: "Rings at \(record.date.formatted(date: .omitted, time: .shortened))")
      } else {
        BarText(title: count == 1 ? "Timer running" : "\(count) timers", detail: "Tap to manage")
      }
    }
  }
}

private struct BarToolSummary: View {
  @ObservedObject var session: FloatingToolSession
  var body: some View {
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      HStack(spacing: 12) {
        BarThumbnail(image: session.renderedFrame())
        BarText(title: session.title, detail: value)
      }
    }
  }
  private var value: String {
    let snapshot = session.snapshot
    guard session.configuration.kind != .teleprompter, !snapshot.value.isEmpty else {
      return session.isPlaying ? "Floating" : "Paused"
    }
    guard let row = snapshot.rows.first else { return snapshot.value }
    return "\(row.label) \(row.value)"
  }
}

private struct BarThumbnail: View {
  let image: UIImage?
  var body: some View {
    Color(.tertiarySystemFill)
      .overlay { if let image { Image(uiImage: image).resizable().scaledToFit() } }
      .frame(width: 64, height: 36)
      .modifier(PictureFrame(radius: 8))
      .accessibilityHidden(true)
  }
}

private struct BarText: View {
  let title: String
  let detail: String
  var body: some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(title).font(.subheadline.weight(.semibold)).lineLimit(1)
      Text(detail).font(.footnote).monospacedDigit().foregroundStyle(.secondary).lineLimit(1)
    }
  }
}

private struct BarPlayPause: View {
  @ObservedObject var session: FloatingToolSession
  var body: some View {
    Button {
      if session.isPlaying { session.pause() } else { session.resume() }
    } label: { BarIcon(name: session.isPlaying ? "pause.fill" : "play.fill") }
      .buttonStyle(.plain)
      .disabled(session.isUpdatingAlarm)
      .accessibilityLabel(session.isPlaying ? "Pause" : "Resume")
      .accessibilityIdentifier("bar-play-pause")
  }
}

private struct BarIcon: View {
  let name: String
  var body: some View {
    Image(systemName: name).font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(Rectangle())
  }
}

/// Every control for what's floating, plus the timers that keep running after
/// their window closes.
struct NowFloatingView: View {
  @EnvironmentObject private var coordinator: CaptureCoordinator
  @EnvironmentObject private var pip: PiPPinController
  @ObservedObject private var alarms = FloatingTimerAlarms.shared
  @ObservedObject private var visualTimers = FloatingVisualTimers.shared
  @Environment(\.dismiss) private var dismiss
  @State private var cancelError: String?
  /// False while playback controls are pushed, so stopping there stays there.
  @State private var isOnTop = false

  private var isFloating: Bool { pip.isActive || pip.status.isBusy }
  private var isEmpty: Bool { !isFloating && alarms.records.isEmpty && visualTimers.sessions.isEmpty }

  var body: some View {
    CodList {
      if isFloating {
        Section {
          ActiveSessionCard()
          if let session = pip.toolSession {
            NavigationLink("Playback controls") { FloatingToolSessionView(session: session) }
          }
          if let video = pip.videoReference {
            Button("Speed, section, crop and sound") { coordinator.route = .init(kind: .video(video)) }
              .accessibilityIdentifier("floating-video-settings")
          } else if pip.toolSession == nil, let image = pip.currentImage {
            Button("Crop this picture") {
              coordinator.route = nil
              coordinator.restoreFromPictureInPicture(image)
            }
            .accessibilityIdentifier("crop-floating-picture")
          }
        }
      }
      if !alarms.records.isEmpty {
        Section("Timer alarms") {
          ForEach(alarms.records) { record in
            VStack(alignment: .leading, spacing: 8) {
              Text("Timer alarm · \(record.date.formatted(date: .omitted, time: .standard))")
              Button("Cancel alarm", role: .destructive) {
                Task {
                  do { try await alarms.cancelTimer(id: record.id) } catch {
                    cancelError = error.localizedDescription
                  }
                }
              }
              .buttonStyle(.borderless)
              .accessibilityIdentifier("cancel-timer-alarm")
            }
          }
        }
      }
      if !visualTimers.sessions.isEmpty {
        Section("Visual timers") {
          TimelineView(.periodic(from: .now, by: 1)) { _ in
            ForEach(visualTimers.sessions) { session in
              VStack(alignment: .leading, spacing: 8) {
                NavigationLink(session.snapshot.isFinished ? "Timer finished" : "Timer · \(session.snapshot.value)") {
                  FloatingToolSessionView(session: session)
                }
                Button(session.snapshot.isFinished ? "Remove timer" : "Cancel timer", role: .destructive) {
                  visualTimers.cancel(session)
                }
                .buttonStyle(.borderless)
              }
            }
          }
        }
      }
    }
    .codFormStyle()
    .navigationTitle(isFloating || isEmpty ? "Now Floating" : "Timers")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
    .alert("Couldn't cancel alarm", isPresented: Binding(get: { cancelError != nil }, set: { if !$0 { cancelError = nil } })) {
      Button("OK", role: .cancel) {}
    } message: { Text(cancelError ?? "") }
    .onAppear { isOnTop = true; if isEmpty { dismiss() } }
    .onDisappear { isOnTop = false }
    .onChange(of: isEmpty) { _, empty in if empty, isOnTop { dismiss() } }
  }
}
