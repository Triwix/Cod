import SwiftUI

/// A picture laid out at one size, then scaled to the space there is, so its
/// parts keep their places on every iPhone.
private struct PictureCanvas<Content: View>: View {
  static var size: CGSize { CGSize(width: 360, height: 440) }
  let background: Color
  @ViewBuilder var content: () -> Content

  var body: some View {
    GeometryReader { geometry in
      let scale = min(geometry.size.width / Self.size.width, geometry.size.height / Self.size.height)
      content()
        .frame(width: Self.size.width, height: Self.size.height)
        .dynamicTypeSize(.large)
        .scaleEffect(scale)
        .frame(width: geometry.size.width, height: geometry.size.height)
    }
    .background(background)
  }
}

private extension Color {
  static let introNight = Color(red: 0.027, green: 0.039, blue: 0.106)
}

/// Cod's own example screenshot, and the steps cut out of it.
@MainActor private enum RecipePicture {
  static let size = CGSize(width: 900, height: 1950)
  static let steps = CGRect(x: 23, y: 919, width: 828, height: 580)
  static let cropped: UIImage? = UIImage(named: "ExampleScreenshot")?.cgImage?.cropping(to: steps).map(UIImage.init(cgImage:))
}

/// A crop on the left; a whole photo, video and document on the right.
struct WholeOrPartPicture: View {
  private let width = 188.0
  private var scale: Double { width / RecipePicture.size.width }

  var body: some View {
    PictureCanvas(background: .introNight) {
      HStack(spacing: 26) {
        VStack(spacing: 8) {
          screenshot
          label("Just a part")
        }
        VStack(spacing: 14) {
          whole("Whole photo") { Image("ExampleLake").resizable().scaledToFit().frame(height: 100) }
          whole("Whole video") {
            Image("ExampleKoi").resizable().scaledToFit().frame(width: 116)
              .overlay {
                Image(systemName: "play.fill").font(.caption).foregroundStyle(.white)
                  .frame(width: 28, height: 28).background(.black.opacity(0.55), in: Circle())
              }
          }
          whole("Whole document") { DocumentPicture().frame(width: 78, height: 102) }
        }
        .frame(width: 116)
      }
    }
  }

  private var screenshot: some View {
    let crop = RecipePicture.steps.applying(.init(scaleX: scale, y: scale))
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    return Image("ExampleScreenshot").resizable()
      .frame(width: width, height: RecipePicture.size.height * scale)
      .overlay { Color.black.opacity(0.5) }
      .overlay(alignment: .topLeading) {
        if let steps = RecipePicture.cropped {
          Image(uiImage: steps).resizable().clipShape(shape)
            .overlay { shape.strokeBorder(.white, lineWidth: 2) }
            .overlay { shape.inset(by: -2).strokeBorder(Color.codActionBackground, lineWidth: 2) }
            .frame(width: crop.width, height: crop.height)
            .offset(x: crop.minX, y: crop.minY)
        }
      }
      .frame(height: 384, alignment: .top)
      .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
  }

  private func whole<Picture: View>(_ title: String, @ViewBuilder picture: () -> Picture) -> some View {
    VStack(spacing: 6) {
      picture().clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
      label(title)
    }
  }

  private func label(_ text: String) -> some View {
    Text(text).font(.footnote.weight(.medium)).foregroundStyle(.white.opacity(0.85))
  }
}

/// A plain page: a heading, text and a small chart.
private struct DocumentPicture: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Capsule().fill(Color(white: 0.2)).frame(width: 38, height: 5)
      ForEach([60.0, 56, 60, 34], id: \.self) { width in line(width) }
      HStack(alignment: .bottom, spacing: 5) {
        ForEach([12.0, 20, 16, 27], id: \.self) { height in
          RoundedRectangle(cornerRadius: 1).fill(Color.codActionBackground).frame(width: 10, height: height)
        }
      }
      .padding(.vertical, 3)
      line(60)
      line(44)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.white)
  }

  private func line(_ width: Double) -> some View {
    Capsule().fill(Color(white: 0.78)).frame(width: width, height: 3)
  }
}

/// The cropped steps floating over another app.
struct OverAnyAppPicture: View {
  private let items = ["2 eggs", "Milk", "Flour", "Sugar", "Blueberries", "Butter"]

  var body: some View {
    PictureCanvas(background: .codCard) {
      VStack(alignment: .leading, spacing: 18) {
        Text("Shopping list").font(.title.weight(.bold)).padding(.bottom, 2)
        ForEach(items, id: \.self) { item in
          HStack(spacing: 12) {
            Circle().strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1.5).frame(width: 21, height: 21)
            Text(item).font(.body)
          }
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .padding(26)
      .overlay(alignment: .bottomTrailing) {
        if let steps = RecipePicture.cropped {
          Image(uiImage: steps).resizable().scaledToFit()
            .frame(width: 262)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: .black.opacity(0.35), radius: 18, y: 8)
            .padding(16)
        }
      }
    }
  }
}

/// The back of an iPhone, with two rings where it's tapped. The rings play
/// one double tap when the page appears.
struct BackTapPicture: View {
  let isShown: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private enum Tap: CaseIterable { case rest, first, lift, second, end }

  var body: some View {
    // Fills its space, unlike the others: the phone runs off the bottom edge.
    GeometryReader { geometry in
      Image("BackTapPhone").resizable().frame(width: 400, height: 440)
        .overlay {
          if reduceMotion { rings(.rest) } else {
            PhaseAnimator(Tap.allCases, trigger: isShown) { rings($0) } animation: { _ in .easeOut(duration: 0.28) }
          }
        }
        .scaleEffect(max(geometry.size.width / 400, geometry.size.height / 440))
        .frame(width: geometry.size.width, height: geometry.size.height)
        .dynamicTypeSize(.large)
    }
  }

  private func rings(_ tap: Tap) -> some View {
    let pressed = tap == .first || tap == .second
    return ZStack {
      Circle().strokeBorder(.white.opacity(pressed ? 0.55 : 0.28), lineWidth: 2.5).frame(width: 150, height: 150)
        .scaleEffect(pressed ? 1.08 : 1)
      Circle().strokeBorder(.white.opacity(pressed ? 0.95 : 0.65), lineWidth: 2.5).frame(width: 100, height: 100)
      Circle().fill(.white).frame(width: 56, height: 56)
        .overlay { Image(systemName: "hand.tap").font(.title2).foregroundStyle(Color.codActionBackground) }
        .scaleEffect(pressed ? 0.86 : 1)
    }
    // Lies on the glass, turned the way the phone is.
    .rotation3DEffect(.degrees(20), axis: (x: 0, y: 1, z: 0))
    .rotationEffect(.degrees(-4))
    .offset(y: 96)
  }
}

/// What starts a float, and the window each one opens.
struct ShortcutsPicture: View {
  var body: some View {
    PictureCanvas(background: .introNight) {
      VStack(spacing: 12) {
        row("square.and.arrow.up", "Share a photo") { Image("ExampleKoi").resizable().scaledToFill() }
        row("mic.fill", "“Hey Siri, float Stopwatch with Cod”") { tool(.stopwatch) }
        row("button.programmable", "Press the Action Button") {
          // The top of the screenshot, where the pancakes are.
          Image("ExampleScreenshot").resizable().scaledToFill().frame(width: 118, height: 66, alignment: .top)
        }
        row("wave.3.right", "Tap an NFC sticker in the kitchen") { tool(.countdown) }
      }
      .padding(.horizontal, 18)
      .environment(\.colorScheme, .dark)
    }
  }

  private func tool(_ kind: FloatingToolKind) -> some View {
    ToolPreview(setup: FloatingToolConfiguration(kind: kind), isLive: false).environment(\.colorScheme, .light)
  }

  private func row<Window: View>(_ icon: String, _ title: String, @ViewBuilder window: () -> Window) -> some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.title3.weight(.medium)).foregroundStyle(.white)
        .frame(width: 30)
      Text(title).font(.subheadline.weight(.medium)).foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      Image(systemName: "arrow.right").font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.5))
      Color.white.frame(width: 118, height: 66).overlay(content: window)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    .padding(12)
    .background(Color(red: 0.114, green: 0.137, blue: 0.275), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }
}
