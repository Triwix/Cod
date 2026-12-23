import SwiftUI

/// A titled grid of tool tiles; one per row at the largest text sizes.
struct ToolGrid<Tiles: View>: View {
  let columns: Int
  @ViewBuilder var tiles: () -> Tiles
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    LazyVGrid(
      columns: Array(
        repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: textSize.isAccessibilitySize ? 1 : columns),
      spacing: 8
    ) { tiles() }
  }
}

/// A small window showing what would float. Tapping it floats; the button
/// under it opens the settings.
struct ToolTile<Preview: View>: View {
  let title: String
  /// `float-tool-<name>` floats and `tool-<name>` opens the editor.
  let name: String
  /// Shows a Pro badge until Pro is unlocked. Opening the tool stays free.
  var isPro = false
  var isFloating = false
  var isEnabled = true
  /// False when tapping opens a screen instead of floating.
  var floats = true
  let onTap: () -> Void
  /// Left out when tapping is the only action.
  var onSettings: (() -> Void)?
  @ViewBuilder var preview: () -> Preview
  @EnvironmentObject private var pro: ProStore
  @Environment(\.dynamicTypeSize) private var textSize

  private var showsBadge: Bool { isPro && !pro.isPro }

  var body: some View {
    let layout = textSize.isAccessibilitySize
      ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
    layout {
      Button(action: onTap) {
        Color.codCard
          .aspectRatio(16 / 9, contentMode: .fit)
          .overlay { preview() }
          .modifier(PictureFrame(radius: 12))
          .overlay {
            if isFloating {
              RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 3)
            }
          }
          .overlay(alignment: .topTrailing) { badge }
      }
      .buttonStyle(PicturePressStyle())
      .disabled(!isEnabled)
      .frame(maxWidth: textSize.isAccessibilitySize ? 130 : .infinity)
      .accessibilityLabel(isFloating ? "\(title), floating" : floats ? "Float \(title)" : title)
      .accessibilityHint(isFloating ? "Opens its controls" : "")
      .accessibilityValue(showsBadge ? "Pro" : "")
      .accessibilityIdentifier(onSettings == nil ? "tool-\(name)" : "float-tool-\(name)")
      caption
    }
  }

  @ViewBuilder private var badge: some View {
    if showsBadge {
      Text("Pro")
        .font(.caption2.weight(.bold)).foregroundStyle(.white)
        .padding(.horizontal, 6).padding(.vertical, 2)
        .background(Color.codActionBackground, in: Capsule())
        .padding(5)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
  }

  @ViewBuilder private var caption: some View {
    if let onSettings {
      Button(action: onSettings) {
        HStack(spacing: 2) {
          titleText
          Spacer(minLength: 0)
          Image(systemName: "slider.horizontal.3")
            .font(.caption.weight(.medium)).foregroundStyle(.secondary)
            .frame(width: 24, height: 24)
            .background(Color(.tertiarySystemFill), in: Circle())
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("\(title) settings")
      .accessibilityValue(showsBadge ? "Pro" : "")
      .accessibilityIdentifier("tool-\(name)")
    } else {
      Button(action: onTap) {
        titleText.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHidden(true)
    }
  }

  private var titleText: some View {
    Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.primary)
      .multilineTextAlignment(.leading).lineLimit(2).minimumScaleFactor(textSize.isAccessibilitySize ? 0.5 : 0.75)
  }
}

/// The real floating window, drawn small. Clocks and readings keep ticking;
/// everything else is drawn once per setup.
struct ToolPreview: View, Equatable {
  let setup: FloatingToolConfiguration
  /// False while something covers the Float tab.
  let isLive: Bool
  @Environment(\.colorScheme) private var colorScheme
  @State private var isVisible = false

  nonisolated static func == (a: ToolPreview, b: ToolPreview) -> Bool { a.setup == b.setup && a.isLive == b.isLive }

  var body: some View {
    Group {
      if setup.kind.showsLiveDate, setup.kind != .speedometer {
        TimelineView(.periodic(from: .now, by: isLive && isVisible ? 1 : 3_600)) { tick in picture(at: tick.date) }
      } else {
        picture(at: .now)
      }
    }
    .onAppear { isVisible = true }
    .onDisappear { isVisible = false }
    .task(id: samples) {
      guard samples else { return }
      let use = SystemMetricsSampler.shared.begin(.init(setup, isFloating: false))
      defer { SystemMetricsSampler.shared.end(use) }
      while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)) }
    }
  }

  /// Speed needs location, so its tile never reads it.
  private var samples: Bool { setup.kind == .system && isLive && isVisible }

  private func picture(at date: Date) -> some View {
    var shown = setup
    shown.interfaceStyle = colorScheme == .dark ? .dark : .light
    var still: SystemMetrics?
    if setup.kind == .speedometer {
      still = SystemMetrics()
      still?.speed = 0
    }
    return Image(uiImage: FloatingToolRenderer.render(configuration: shown, elapsed: 0, date: date, metrics: still))
      .resizable().scaledToFit()
      .modifier(WindowFill(color: shown.colors.background))
  }
}

/// Fills the rest of the tile with the window's own color, so a window of
/// another shape has no bands beside it.
private struct WindowFill: ViewModifier {
  let color: UIColor
  func body(content: Content) -> some View {
    content.frame(maxWidth: .infinity, maxHeight: .infinity).background(Color(uiColor: color))
  }
}

/// The text that would float: the unfinished draft, or the sample without one.
struct TextToolPreview: View, Equatable {
  let draft: TextReferenceDraft
  @Environment(\.colorScheme) private var colorScheme

  nonisolated static func == (a: TextToolPreview, b: TextToolPreview) -> Bool { a.draft == b.draft }

  var body: some View {
    if let image {
      Image(uiImage: image).resizable().scaledToFit()
        .modifier(WindowFill(color: draft.prepared(for: style).colors.background))
    }
  }

  private var style: UIUserInterfaceStyle { colorScheme == .dark ? .dark : .light }

  private var image: UIImage? {
    guard draft.teleprompterEnabled else { return try? draft.stillImage(for: style) }
    var setup = draft.prepared(for: style)
    setup.prompterCountdownEnabled = false
    return FloatingToolRenderer.render(configuration: setup, elapsed: 0, date: .now)
  }
}
