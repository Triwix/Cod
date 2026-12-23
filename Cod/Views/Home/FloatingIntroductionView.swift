import SwiftUI

/// Four pictures, then out of the way. It opens by itself once, on the first
/// plain launch, and any time from the Float tab's card or Settings. Nothing
/// here is required: incoming Shortcuts and shares need no setup.
struct FloatingIntroductionView: View {
  /// Closes the introduction when it isn't on a navigation stack of its own.
  var onFinish: (() -> Void)?

  @EnvironmentObject private var settings: AppSettings
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.verticalSizeClass) private var heightClass
  @State private var page = IntroPage.whole
  @State private var installingShortcut: FloatShortcut?

  /// Large text and landscape show every page in one list instead.
  private var scrolls: Bool { textSize.isAccessibilitySize || heightClass == .compact }

  var body: some View {
    Group { if scrolls { list } else { pages } }
      .background(Color.codPage.ignoresSafeArea())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button("Skip") { finish() }.accessibilityIdentifier("skip-introduction")
        }
      }
      .toolbar(.hidden, for: .tabBar)
      .sheet(item: $installingShortcut) { shortcut in
        if let url = shortcut.fileURL { ShortcutInstaller(url: url) }
      }
  }

  private var pages: some View {
    VStack(spacing: 0) {
      TabView(selection: $page) {
        ForEach(IntroPage.allCases) { item in
          VStack(spacing: 20) {
            picture(item).frame(maxWidth: .infinity, maxHeight: .infinity)
            words(item).multilineTextAlignment(.center)
          }
          .padding(.horizontal, 20)
          .tag(item)
        }
      }
      .tabViewStyle(.page(indexDisplayMode: .never))
      dots.padding(.vertical, 16)
      footer
        // The same height on every page, so the pictures don't jump.
        .frame(maxWidth: .infinity, minHeight: 156, alignment: .bottom)
        .padding(.horizontal, 20).padding(.bottom, 8)
    }
    .frame(maxWidth: 560).frame(maxWidth: .infinity)
  }

  private var list: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 32) {
        ForEach(IntroPage.allCases) { item in
          VStack(alignment: .leading, spacing: 12) {
            picture(item).frame(height: 260)
            words(item)
            installButton(item)
          }
        }
        finishButton(.primary)
        links
      }
      .padding(20)
      .frame(maxWidth: 560).frame(maxWidth: .infinity)
    }
  }

  private func words(_ item: IntroPage) -> some View {
    VStack(alignment: scrolls ? .leading : .center, spacing: 8) {
      Text(item.title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
        .minimumScaleFactor(0.7).lineLimit(scrolls ? nil : 1)
      Text(item.detail).font(.body).foregroundStyle(.secondary)
        // Four lines on every page, so the pictures stay the same size.
        .lineLimit(scrolls ? 20 : 4, reservesSpace: !scrolls)
    }
  }

  @ViewBuilder private func picture(_ item: IntroPage) -> some View {
    Group {
      switch item {
      case .whole: WholeOrPartPicture()
      case .float: OverAnyAppPicture()
      case .backTap: BackTapPicture(isShown: scrolls || page == .backTap)
      case .shortcuts: ShortcutsPicture()
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    .accessibilityHidden(true)
  }

  private var dots: some View {
    HStack(spacing: 8) {
      ForEach(IntroPage.allCases) { item in
        Capsule().fill(item == page ? Color.codActionBackground : Color.secondary.opacity(0.35))
          .frame(width: item == page ? 22 : 8, height: 8)
      }
    }
    .animation(.snappy, value: page)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Page \(page.rawValue + 1) of \(IntroPage.allCases.count)")
    .accessibilityIdentifier("introduction-page")
  }

  @ViewBuilder private var footer: some View {
    VStack(spacing: 8) {
      installButton(page)
      if page == .shortcuts {
        finishButton(page.shortcut?.fileURL == nil ? .primary : .secondary)
        links
      } else {
        Button { withAnimation { page = page.next } } label: { Text("Continue").frame(maxWidth: .infinity) }
          .buttonStyle(CodActionStyle(emphasis: page.shortcut?.fileURL == nil ? .primary : .secondary))
          .accessibilityIdentifier("continue-introduction")
      }
    }
  }

  @ViewBuilder private func installButton(_ item: IntroPage) -> some View {
    if let shortcut = item.shortcut, shortcut.fileURL != nil {
      Button { installingShortcut = shortcut } label: {
        Label(item.installTitle, systemImage: "plus.circle.fill").frame(maxWidth: .infinity)
      }
      .buttonStyle(CodActionStyle())
      .accessibilityHint("Opens the share sheet. Choose Shortcuts, then Add Shortcut.")
      .accessibilityIdentifier(item == .backTap ? "intro-install-crop-shortcut" : "intro-install-shortcut")
    }
  }

  private func finishButton(_ emphasis: CodActionStyle.Emphasis) -> some View {
    Button { finish() } label: { Text("Start Floating").frame(maxWidth: .infinity) }
      .buttonStyle(CodActionStyle(emphasis: emphasis))
      .accessibilityIdentifier("finish-introduction")
  }

  private var links: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: 24) { linkButtons }
      VStack(alignment: .leading, spacing: 0) { linkButtons }
    }
    .font(.subheadline)
  }

  @ViewBuilder private var linkButtons: some View {
    NavigationLink("Shortcut ideas") { ShortcutIdeasView() }
      .frame(minHeight: 44).accessibilityIdentifier("intro-shortcut-ideas")
    NavigationLink("All setup options") { OneTapFloatGuide() }
      .frame(minHeight: 44).accessibilityLabel("All setup options and troubleshooting")
  }

  private func finish() {
    settings.hasCompletedIntroduction = true
    if let onFinish { onFinish() } else { dismiss() }
  }
}

enum IntroPage: Int, CaseIterable, Identifiable {
  case whole, float, backTap, shortcuts

  var id: Int { rawValue }
  var next: IntroPage { IntroPage(rawValue: rawValue + 1) ?? self }

  var title: String {
    switch self {
    case .whole: return "All of it, or just a part"
    case .float: return "Float it over any app"
    case .backTap: return "Tap the back to snip"
    case .shortcuts: return "Start it from anywhere"
    }
  }

  var detail: String {
    switch self {
    case .whole:
      return "Float a whole photo, video or document. Or crop to the part you need: drag a box, or tap an outlined block. Videos and documents are in Cod Pro."
    case .float: return "Wait for the window to appear, then switch apps. Drag it anywhere and pinch to resize."
    case .backTap: return "Add the Shortcut, then choose it in Settings → Accessibility → Touch → Back Tap. It's optional."
    case .shortcuts: return "The Share Sheet, Siri, the Action Button or an automation can all start a float. Cod opens for a moment to show the window."
    }
  }

  /// The ready-made Shortcut this page offers.
  var shortcut: FloatShortcut? {
    switch self {
    case .whole, .float: return nil
    case .backTap: return .screenshotCrop
    case .shortcuts: return .shareImage
    }
  }

  var installTitle: String { self == .backTap ? "Add Crop Shortcut" : "Add Float with Cod" }
}
