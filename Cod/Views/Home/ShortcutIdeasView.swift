import AppIntents
import SwiftUI

/// What Shortcuts can do with Cod beyond the three ready-made ones.
struct ShortcutIdeasView: View {
  @EnvironmentObject private var pro: ProStore
  @State private var installingShortcut: FloatShortcut?

  /// The name Siri listens for, which is the one under the icon.
  static let appName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String ?? "Cod"

  var body: some View {
    CodList {
      Section {
        phrase("Float Stopwatch", "Or Current Time, World Clock, Pomodoro, System Monitor or Speedometer")
        phrase("Float my latest screenshot", "The whole screenshot, straight away")
        phrase("Snip", "Opens your latest screenshot ready to crop", id: "idea-snip")
        phrase("Stop floating", "Closes the window")
      } header: {
        Label("Ask Siri · no setup", systemImage: "mic")
      } footer: {
        Text("These also show up when you search for Cod in Spotlight.\(pro.isPro ? "" : " World Clock, Pomodoro, System Monitor and Speedometer need Cod Pro to float.")")
      }

      Section {
        ForEach(FloatShortcut.allCases) { shortcut in
          if shortcut.fileURL != nil {
            Button { installingShortcut = shortcut } label: {
              CodRowLabel(shortcut.rawValue, systemImage: "plus.circle", detail: shortcut.use)
                .foregroundStyle(Color.primary)
            }
            .accessibilityHint("Opens the share sheet. Choose Shortcuts, then Add Shortcut.")
          }
        }
      } header: {
        Label("Ready-made", systemImage: "square.and.arrow.down")
      } footer: {
        Text("Choose Shortcuts, then Add Shortcut.")
      }

      Section {
        idea("Action Button", "button.programmable",
             "iPhone Settings → **Action Button → Shortcut**, then choose **Screenshot and Crop with Cod**. On iPhones that have one.")
        idea("NFC sticker", "wave.3.right",
             "Stick one by the stove. In Shortcuts: **Automation → NFC → Scan**, then add **Float Timer With Cod**. Tap your iPhone on it and the timer floats.")
        idea("Home Screen icon", "app.badge.checkmark",
             "Make a Shortcut with **Float Timer With Cod** set to 5 minutes, then choose **Add to Home Screen** from its menu.")
      } header: {
        Label("One press", systemImage: "hand.tap")
      }

      Section {
        idea("When you get to the gym", "figure.run",
             "**Automation → Arrive**, then **Float Tool With Cod** set to Stopwatch.")
        idea("When Work Focus turns on", "briefcase",
             "**Automation → Focus**, then **Float Tool With Cod** set to Pomodoro.", needsPro: true)
        idea("Every weekday at 9", "calendar",
             "**Automation → Time of Day**, then **Float Tool With Cod** set to World Clock.", needsPro: true)
      } header: {
        Label("Automations", systemImage: "clock.arrow.2.circlepath")
      } footer: {
        Text("Choose Run Immediately if you don't want to be asked. Cod has to open to start a window, so your iPhone needs to be unlocked.")
      }

      Section {
        idea("One tap, your choice", "list.bullet",
             "Start with **Choose from Menu** and put a Timer, a Stopwatch and **Take Screenshot → Crop With Cod** under it. Give it to Back Tap.")
        idea("Say it, then read it", "waveform",
             "**Dictate Text**, then **Float Text With Cod**.", needsPro: true)
        idea("Today's document", "doc.text",
             "**Get File** for the one you use every day, then **Open Document With Cod**.", needsPro: true)
      } header: {
        Label("Build your own", systemImage: "square.2.layers.3d")
      }

      Section {
        DisclosureGroup("Every Cod action") {
          ForEach(Self.actions, id: \.self) { Text($0).font(.subheadline) }
        }
        .accessibilityIdentifier("shortcut-actions")
        ShortcutsLink().frame(maxWidth: .infinity)
      } footer: {
        Text("In the Shortcuts app, search for Cod to find these.")
      }
    }
    .codFormStyle()
    .navigationTitle("Shortcut Ideas")
    .navigationBarTitleDisplayMode(.inline)
    .sheet(item: $installingShortcut) { shortcut in
      if let url = shortcut.fileURL { ShortcutInstaller(url: url) }
    }
  }

  /// Every action Cod adds to the Shortcuts app.
  static let actions = [
    "Float With Cod", "Crop With Cod", "Float Latest Screenshot", "Crop Latest Screenshot",
    "Float Timer With Cod", "Float Tool With Cod", "Float Text With Cod", "Float Video With Cod",
    "Open Video Link With Cod", "Float PDF Page With Cod", "Open Document With Cod",
    "Float Saved Reference", "Stop Floating",
  ]

  private func phrase(_ words: String, _ detail: String, id: String? = nil) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("“\(words) with \(Self.appName)”").font(.body.weight(.medium))
      Text(detail).font(.footnote).foregroundStyle(.secondary)
    }
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(id ?? "idea-phrase")
  }

  private func idea(_ title: String, _ icon: String, _ steps: String, needsPro: Bool = false) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: icon).font(.body).foregroundStyle(.secondary).frame(width: 24).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        HStack(spacing: 6) {
          Text(title).font(.body.weight(.medium))
          if needsPro, !pro.isPro {
            Text("Pro").font(.caption2.weight(.bold)).foregroundStyle(.white)
              .padding(.horizontal, 6).padding(.vertical, 2)
              .background(Color.codActionBackground, in: Capsule())
          }
        }
        Text(.init(steps)).font(.subheadline).foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.vertical, 2)
    .accessibilityElement(children: .combine)
  }
}

private extension FloatShortcut {
  var use: String {
    switch self {
    case .shareImage: return "Share a picture from any app and it floats"
    case .screenshot: return "For Back Tap: floats what's on screen"
    case .screenshotCrop: return "For Back Tap: opens what's on screen to crop"
    }
  }
}
