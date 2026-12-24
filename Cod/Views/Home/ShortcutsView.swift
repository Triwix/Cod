import AppIntents
import SwiftUI

/// Every way to start a float from outside Cod: the ready-made Shortcuts, how
/// to set them up, what to say to Siri, and the guide.
struct ShortcutsView: View {
  @Environment(\.openURL) private var openURL

  var body: some View {
    NavigationStack {
      CodList {
        Section {
          ReadyMadeShortcuts()
          NavigationLink { OneTapFloatGuide() } label: {
            CodRowLabel("Set up fast floating", systemImage: "list.number",
                        detail: "Steps for Back Tap, the Share Sheet, Control Center and the Lock Screen")
          }
          .accessibilityLabel("Set up fast floating")
        } header: {
          Text("Add once, use anywhere")
        } footer: {
          Text("Tap one, choose Shortcuts, then Add Shortcut.")
        }

        Section {
          SiriPhrases()
        } header: {
          Text("Ask Siri")
        } footer: {
          SiriPhrases.Note()
        }

        Section {
          NavigationLink { ShortcutIdeasView() } label: {
            CodRowLabel("Shortcut ideas", systemImage: "lightbulb",
                        detail: "The Action Button, NFC stickers, automations and your own")
          }
          .accessibilityLabel("Shortcut ideas")
          .accessibilityIdentifier("shortcuts-ideas")
          Button {
            if let url = URL(string: "shortcuts://") { openURL(url) }
          } label: {
            CodRowLabel("Open the Shortcuts app", systemImage: "arrow.up.forward.app").foregroundStyle(Color.primary)
          }
        } header: {
          Text("Go further")
        }

        Section {
          NavigationLink { FloatingIntroductionView() } label: { CodRowLabel("Guide", systemImage: "questionmark.circle") }
            .accessibilityIdentifier("reopen-introduction")
          DisclosureGroup {
            Text("The Cod app icon runs a Share extension. iOS doesn't let that extension launch Cod directly; the full app must open to start PiP. Tap its notification or open Cod manually.")
            Text("The Float with Cod Share Shortcut opens Cod directly and avoids the notification tap. Focus, summaries and banner settings may hide or delay a notification.")
            Text("One tap float skips cropping; it doesn't open Cod automatically. Explicit Float Shortcuts always float their supplied image. Photo and screenshot buttons always follow the action you choose.")
          } label: {
            CodRowLabel("Why sharing needs another step", systemImage: "square.and.arrow.up").foregroundStyle(Color.primary)
          }
          .font(.subheadline).foregroundStyle(.secondary)
          .accessibilityIdentifier("share-route-explanation")
        } header: {
          Text("Learn")
        }
      }
      .codFormStyle()
      .floatingBar()
      .navigationTitle("Shortcuts")
    }
  }
}

/// One row for each signed Shortcut that comes with Cod.
struct ReadyMadeShortcuts: View {
  @State private var installing: FloatShortcut?

  var body: some View {
    ForEach(FloatShortcut.allCases) { shortcut in
      if shortcut.fileURL != nil {
        Button { installing = shortcut } label: {
          HStack {
            CodRowLabel(shortcut.rawValue, systemImage: shortcut.icon, detail: shortcut.use)
            Spacer(minLength: 8)
            Image(systemName: "plus.circle.fill").font(.title3).foregroundStyle(Color.accentColor).accessibilityHidden(true)
          }
          .foregroundStyle(Color.primary)
          .contentShape(Rectangle())
        }
        .accessibilityHint("Opens the share sheet. Choose Shortcuts, then Add Shortcut.")
        // One sheet for the whole group, on the row that's always there.
        .sheet(item: shortcut == .shareImage ? $installing : .constant(nil)) { item in
          if let url = item.fileURL { ShortcutInstaller(url: url) }
        }
      }
    }
  }
}

/// What Siri understands with no setup.
struct SiriPhrases: View {
  /// The name Siri listens for, which is the one under the icon.
  static let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Cod"

  var body: some View {
    phrase("Float Stopwatch", "Or Current Time, World Clock, Pomodoro, System Monitor or Speedometer")
    phrase("Float my latest screenshot", "The whole screenshot, straight away")
    phrase("Snip", "Opens your latest screenshot ready to crop", id: "idea-snip")
    phrase("Stop floating", "Closes the window")
  }

  private func phrase(_ words: String, _ detail: String, id: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("“\(words) with \(Self.appName)”").font(.body.weight(.medium))
      Text(detail).font(.footnote).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id ?? "idea-phrase")
  }

  struct Note: View {
    @EnvironmentObject private var pro: ProStore
    var body: some View {
      Text("No setup needed. These also show up when you search for Cod in Spotlight.\(pro.isPro ? "" : " World Clock, Pomodoro, System Monitor and Speedometer need Cod Pro to float.")")
    }
  }
}

private extension FloatShortcut {
  var icon: String {
    switch self {
    case .shareImage: return "square.and.arrow.up"
    case .screenshot: return "hand.tap"
    case .screenshotCrop: return "crop"
    }
  }

  var use: String {
    switch self {
    case .shareImage: return "Share a picture from any app and it floats"
    case .screenshot: return "For Back Tap: floats what's on screen"
    case .screenshotCrop: return "For Back Tap: opens what's on screen to crop"
    }
  }
}
