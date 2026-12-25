import SwiftUI

/// The guide in five pages: what Cod is for, how to float, what can float,
/// every way to start one, and what Pro adds. It opens by itself once, on
/// the first plain launch, and again from the Float tab's question mark or
/// the Shortcuts tab. Nothing here is required: incoming Shortcuts and shares
/// need no setup.
struct FloatingIntroductionView: View {
  /// Closes the introduction when it isn't on a navigation stack of its own.
  var onFinish: (() -> Void)?

  @EnvironmentObject private var settings: AppSettings
  @EnvironmentObject private var coordinator: CaptureCoordinator
  @ObservedObject private var pro = ProStore.shared
  @Environment(\.dismiss) private var dismiss
  @Environment(\.dynamicTypeSize) private var textSize
  @Environment(\.verticalSizeClass) private var heightClass
  @State private var page = IntroPage.keep

  /// Large text and landscape show every page in one list instead.
  private var scrolls: Bool { textSize.isAccessibilitySize || heightClass == .compact }

  var body: some View {
    Group { if scrolls { list } else { pages } }
      .background(Color.codPage.ignoresSafeArea())
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarTrailing) {
          Button(settings.hasCompletedIntroduction ? "Close" : "Skip") { finish() }.accessibilityIdentifier("skip-introduction")
        }
      }
      .toolbar(.hidden, for: .tabBar)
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
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .bottom)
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
            if item == .anywhere { setupLinks }
          }
        }
        VStack(spacing: 8) { finishButton; proButton }
      }
      .padding(20)
      .frame(maxWidth: 560).frame(maxWidth: .infinity)
    }
  }

  private func words(_ item: IntroPage) -> some View {
    VStack(alignment: scrolls ? .leading : .center, spacing: 8) {
      Text(item.title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
        .minimumScaleFactor(0.7).lineLimit(scrolls ? nil : 1)
      Text(item == .pro ? proDetail : item.detail).font(.body).foregroundStyle(.secondary)
        // Four lines on every page, so the pictures stay the same size.
        .lineLimit(scrolls ? 20 : 4, reservesSpace: !scrolls)
    }
  }

  @ViewBuilder private func picture(_ item: IntroPage) -> some View {
    Group {
      switch item {
      case .keep: OverAnyAppPicture(isShown: scrolls || page == .keep)
      case .steps: ThreeStepsPicture()
      case .everything: EverythingPicture(isShown: scrolls || page == .everything)
      case .anywhere: AnywherePicture(isShown: scrolls || page == .anywhere)
      case .pro: ProPicture()
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(item.pictureLabel)
    .accessibilityAddTraits(.isImage)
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

  private var footer: some View {
    VStack(spacing: 8) {
      if page == .pro {
        // Pro sits where Continue was on every page before it.
        finishButton
        proButton
      } else {
        if page == .anywhere { setupLinks }
        Button { withAnimation { page = page.next } } label: { Text("Continue").frame(maxWidth: .infinity) }
          .buttonStyle(CodActionStyle())
          .accessibilityIdentifier("continue-introduction")
      }
    }
  }

  /// Every ready-made Shortcut with its steps, then what else to build.
  private var setupLinks: some View {
    let layout = scrolls ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
    return layout {
      NavigationLink { OneTapFloatGuide() } label: {
        HStack(spacing: 8) {
          Image(systemName: "square.2.layers.3d.fill").accessibilityHidden(true)
          Text("Set Up Shortcuts").lineLimit(scrolls ? nil : 1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
      }
        .accessibilityLabel("Set up Back Tap and Shortcuts").accessibilityIdentifier("intro-setup")
      NavigationLink { ShortcutIdeasView() } label: {
        // Only as wide as its words, so the setup button gets the rest.
        Text("Get Ideas").frame(maxWidth: scrolls ? .infinity : nil).fixedSize(horizontal: !scrolls, vertical: false)
      }
        .accessibilityLabel("Shortcut ideas").accessibilityIdentifier("intro-shortcut-ideas")
    }
    .buttonStyle(CodActionStyle(emphasis: .secondary))
  }

  @ViewBuilder private var proButton: some View {
    if !pro.isPro {
      Button { coordinator.proPrompt = .init(feature: nil) } label: {
        Text(ProCopy.offerButton(trial: pro.trials[.yearly])).frame(maxWidth: .infinity)
      }
      .buttonStyle(CodActionStyle())
      .accessibilityHint("Shows plans and prices")
      .accessibilityIdentifier("intro-pro")
    }
  }

  private var finishButton: some View {
    Button { finish() } label: { Text(pro.isPro ? "Start Floating" : "Continue with Free").frame(maxWidth: .infinity) }
      .buttonStyle(CodActionStyle(emphasis: pro.isPro ? .primary : .secondary))
      .accessibilityIdentifier("finish-introduction")
  }

  private var proDetail: String {
    pro.isPro
      ? "You have Pro, so all of this is ready to float."
      : ProCopy.offer(yearly: pro.products[.yearly]?.displayPrice, trial: pro.trials[.yearly])
  }

  private func finish() {
    settings.hasCompletedIntroduction = true
    if let onFinish { onFinish() } else { dismiss() }
  }
}

enum IntroPage: Int, CaseIterable, Identifiable {
  case keep, steps, everything, anywhere, pro

  var id: Int { rawValue }
  var next: IntroPage { IntroPage(rawValue: rawValue + 1) ?? self }

  var title: String {
    switch self {
    case .keep: return "Keep anything in view"
    case .steps: return "Tap it, then float it"
    case .everything: return "Float almost anything"
    case .anywhere: return "Start it from anywhere"
    case .pro: return "Unlock everything with Pro"
    }
  }

  var detail: String {
    switch self {
    case .keep:
      return "Cod floats a small window over your other apps, like a recipe while you shop or a video while you take notes."
    case .steps:
      return "The window follows you from app to app until you close it. Drag to move it and pinch to resize. Recents keeps it for next time."
    case .everything:
      return "Your photos, videos and files, notes and scripts, live tools, and any video you find in Safari that allows it."
    case .anywhere:
      return "Cod plugs into Shortcuts, so one gesture, phrase or automation can start a float. Cod opens briefly to show the window."
    case .pro:
      return ProCopy.offer(yearly: nil, trial: nil)
    }
  }

  /// What the picture shows, for VoiceOver.
  var pictureLabel: String {
    switch self {
    case .keep: return "A timer over the Home Screen, a script scrolling over a video call, a recipe over a grocery page, a booking code over a check-in form and a video over notes"
    case .steps: return "One, tap a picture or tool. Two, tap Float, or crop a part. Three, use any app. The same window stays on top of messages, the web and maps"
    case .everything: return "Photos, videos and GIFs, PDFs and documents, notes and scripts, timers and clocks, World Clock, web videos, battery and network"
    case .anywhere: return "Double-tap the back of your iPhone, share a photo, ask Siri, press the Action Button, or use Control Center, a Home Screen widget, an NFC sticker or any automation"
    case .pro: return "Free has photos, cropping, Timer, Stopwatch, Current Time, Back Tap and Safari Video. Pro adds " + ProFeature.allCases.map(\.title).joined(separator: ", ")
    }
  }
}
