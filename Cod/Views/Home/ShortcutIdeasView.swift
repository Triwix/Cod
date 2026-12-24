import AppIntents
import SwiftUI

/// What Shortcuts can do with Cod beyond the three ready-made ones.
struct ShortcutIdeasView: View {
  @EnvironmentObject private var pro: ProStore

  var body: some View {
    CodList {
      Section {
        SiriPhrases()
      } header: {
        Label("Ask Siri · no setup", systemImage: "mic")
      } footer: {
        SiriPhrases.Note()
      }

      Section {
        ReadyMadeShortcuts()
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
  }

  /// Every action Cod adds to the Shortcuts app.
  static let actions = [
    "Float With Cod", "Crop With Cod", "Float Latest Screenshot", "Crop Latest Screenshot",
    "Float Timer With Cod", "Float Tool With Cod", "Float Text With Cod", "Float Video With Cod",
    "Open Video Link With Cod", "Float PDF Page With Cod", "Open Document With Cod",
    "Float Saved Reference", "Stop Floating",
  ]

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
