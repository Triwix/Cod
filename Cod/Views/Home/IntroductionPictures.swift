import SwiftUI

/// A picture laid out at one size, then scaled to the space there is, so its
/// parts keep their places on every iPhone.
private struct PictureCanvas<Content: View>: View {
  static var size: CGSize { CGSize(width: 360, height: 440) }
  var background: Color = .introNight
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
  static let introCard = Color(red: 0.114, green: 0.137, blue: 0.275)
}

/// Cod's own example screenshot, and the steps cut out of it.
@MainActor private enum RecipePicture {
  static let size = CGSize(width: 900, height: 1950)
  static let steps = CGRect(x: 23, y: 919, width: 828, height: 580)
  static let cropped: UIImage? = UIImage(named: "ExampleScreenshot")?.cgImage?.cropping(to: steps).map(UIImage.init(cgImage:))
}

/// Cod's window over five everyday screens, one after another. Each screen has
/// the window someone would want there.
struct OverAnyAppPicture: View {
  let isShown: Bool
  @State private var scene = Scene.home
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  enum Scene: Int, CaseIterable {
    case home, call, shop, checkIn, notes
    var next: Scene { Scene(rawValue: rawValue + 1) ?? .home }
    /// The script needs a moment longer to be seen moving.
    var seconds: Double { self == .call ? 4.5 : 2.8 }
  }

  var body: some View {
    ZStack {
      ForEach(Scene.allCases, id: \.self) { item in
        if item == scene {
          ZStack {
            screen(item)
            PictureCanvas(background: .clear) { window(item) }
              .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
          }
          .transition(.opacity)
        }
      }
    }
    .environment(\.colorScheme, .light)
    .task(id: isShown) {
      guard isShown else { return }
      while (try? await Task.sleep(for: .seconds(scene.seconds))) != nil {
        withAnimation(.easeInOut(duration: 0.5)) { scene = scene.next }
      }
    }
  }

  @ViewBuilder private func screen(_ item: Scene) -> some View {
    switch item {
    case .home: HomeScreen()
    case .call: CallScreen()
    case .shop: ShopScreen()
    case .checkIn: CheckInScreen()
    case .notes: NotesScreen()
    }
  }

  @ViewBuilder private func window(_ item: Scene) -> some View {
    switch item {
    case .home: picture(Self.timer, width: 214).position(x: 226, y: 132)
    case .call:
      ScrollingScript(isShown: isShown, fontSize: 16).frame(width: 268, height: 128)
        .modifier(FloatingWindow()).position(x: 180, y: 122)
    case .shop: picture(RecipePicture.cropped, width: 232).position(x: 222, y: 282)
    case .checkIn: BookingPicture().modifier(FloatingWindow()).position(x: 214, y: 342)
    case .notes:
      ExampleVideo(plays: isShown).frame(width: 236, height: 133).modifier(FloatingWindow()).position(x: 222, y: 336)
    }
  }

  @ViewBuilder private func picture(_ image: UIImage?, width: Double) -> some View {
    if let image { Image(uiImage: image).resizable().scaledToFit().frame(width: width).modifier(FloatingWindow()) }
  }

  // The real window, drawn as it floats.
  private static let timer: UIImage = {
    var setup = FloatingToolConfiguration(kind: .countdown)
    setup.interfaceStyle = .light
    return FloatingToolRenderer.render(configuration: setup, elapsed: 78, date: .now)
  }()
}

private struct FloatingWindow: ViewModifier {
  func body(content: Content) -> some View {
    content.clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
      .shadow(color: .black.opacity(0.38), radius: 16, y: 8)
  }
}

/// Cod's example video, moving while its page is the one on screen.
private struct ExampleVideo: View {
  let plays: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    PreviewPicture(
      image: UIImage(named: "ExampleKoi"), clip: .example,
      plays: plays && !reduceMotion && !ProcessInfo.processInfo.isLowPowerModeEnabled)
  }
}

private struct StatusBar: View {
  let time: String
  var body: some View {
    HStack(spacing: 6) {
      Text(time).font(.subheadline.weight(.semibold))
      Spacer()
      Image(systemName: "wifi").font(.footnote.weight(.semibold))
      Image(systemName: "battery.75percent").font(.footnote)
    }
    .padding(.horizontal, 26).frame(height: 44)
  }
}

/// A Home Screen with blank apps.
private struct HomeScreen: View {
  private let tints: [Color] = [
    .init(red: 0.33, green: 0.55, blue: 0.93), .init(red: 0.95, green: 0.95, blue: 0.97), .init(red: 0.30, green: 0.73, blue: 0.56),
    .init(red: 0.96, green: 0.66, blue: 0.32), .init(red: 0.20, green: 0.22, blue: 0.30), .init(red: 0.90, green: 0.42, blue: 0.42),
    .init(red: 0.56, green: 0.48, blue: 0.86), .init(red: 0.95, green: 0.95, blue: 0.97),
  ]

  var body: some View {
    PictureCanvas(background: .clear) {
      VStack(spacing: 0) {
        StatusBar(time: "9:41").foregroundStyle(.white)
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(62), spacing: 20), count: 4), spacing: 16) {
          ForEach(Array([0, 1, 2, 3, 4, 5, 6, 0, 3, 2, 7, 5].enumerated()), id: \.offset) { _, tint in
            VStack(spacing: 7) {
              app(tint)
              Capsule().fill(.white.opacity(0.75)).frame(width: 38, height: 5)
            }
          }
        }
        .padding(.top, 14)
        Spacer(minLength: 0)
        HStack(spacing: 20) { ForEach([2, 0, 1, 5], id: \.self) { app($0) } }
          .padding(12)
          .background(.white.opacity(0.32), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
          .padding(.bottom, 14)
      }
    }
    .background { Image("ExampleDunes").resizable().scaledToFill() }
    .clipped()
  }

  private func app(_ index: Int) -> some View {
    RoundedRectangle(cornerRadius: 15, style: .continuous).fill(tints[index].gradient)
      .frame(width: 62, height: 62)
  }
}

/// A video call, under the script being read on it.
private struct CallScreen: View {
  var body: some View {
    PictureCanvas(background: Color(white: 0.09)) {
      VStack(spacing: 0) {
        StatusBar(time: "9:41").foregroundStyle(.white)
        person("Ana", .init(red: 0.24, green: 0.42, blue: 0.56), size: 104)
          .overlay(alignment: .bottomTrailing) {
            person("", .init(red: 0.50, green: 0.36, blue: 0.52), size: 40)
              .frame(width: 84, height: 104)
              .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color(white: 0.09), lineWidth: 3) }
              .padding(10)
          }
          .padding(.horizontal, 14)
        HStack(spacing: 18) {
          control("mic.fill", Color(white: 0.26)); control("video.fill", Color(white: 0.26)); control("phone.down.fill", .red)
        }
        .padding(.vertical, 14)
      }
    }
  }

  private func person(_ name: String, _ color: Color, size: Double) -> some View {
    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(color.gradient)
      .overlay(alignment: .bottom) {
        Image(systemName: "person.fill").font(.system(size: size)).foregroundStyle(.white.opacity(0.85)).padding(.bottom, size * 0.4)
      }
      .overlay(alignment: .bottomLeading) { Text(name).font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(10) }
  }

  private func control(_ icon: String, _ fill: Color) -> some View {
    Image(systemName: icon).font(.body.weight(.semibold)).foregroundStyle(.white)
      .frame(width: 62, height: 44).background(fill, in: Capsule())
  }
}

/// A grocery page in a browser, under the recipe it's for.
private struct ShopScreen: View {
  var body: some View {
    PictureCanvas(background: .white) {
      VStack(alignment: .leading, spacing: 0) {
        StatusBar(time: "9:41")
        VStack(alignment: .leading, spacing: 14) {
          Text("Baking basics").font(.title2.weight(.bold))
          ForEach([("Flour", "$3.20"), ("Eggs, 12", "$4.10"), ("Milk", "$2.80"), ("Blueberries", "$3.90"), ("Butter", "$4.50")], id: \.0) { item in
            HStack(spacing: 12) {
              RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color(white: 0.92)).frame(width: 42, height: 42)
              VStack(alignment: .leading, spacing: 1) {
                Text(item.0).font(.subheadline.weight(.semibold))
                Text(item.1).font(.footnote).foregroundStyle(.secondary)
              }
              Spacer()
              Text("Add").font(.footnote.weight(.semibold)).foregroundStyle(Color(red: 0.12, green: 0.5, blue: 0.3))
                .padding(.horizontal, 14).frame(height: 30)
                .background(Color(red: 0.88, green: 0.95, blue: 0.9), in: Capsule())
            }
          }
        }
        .padding(.horizontal, 24)
        Spacer(minLength: 0)
        HStack {
          Image(systemName: "textformat.size").foregroundStyle(.secondary)
          Spacer()
          Text("market.example")
          Spacer()
          Image(systemName: "arrow.clockwise").foregroundStyle(.secondary)
        }
        .font(.subheadline).padding(.horizontal, 16).frame(height: 44)
        .background(Color(white: 0.94), in: Capsule())
        .padding(.horizontal, 24).padding(.bottom, 14)
      }
      .background(.white)
    }
  }
}

/// Checking in for a flight, which asks for a code from an email.
private struct CheckInScreen: View {
  private let ink = Color(red: 0.10, green: 0.20, blue: 0.42)

  var body: some View {
    PictureCanvas(background: .white) {
      VStack(alignment: .leading, spacing: 0) {
        StatusBar(time: "9:41")
        VStack(alignment: .leading, spacing: 16) {
          Text("Check in").font(.title.weight(.bold)).foregroundStyle(ink)
          field("Last name", "Rivera", isActive: false)
          field("Confirmation code", "QX7R", isActive: true)
          Text("Continue").font(.body.weight(.semibold)).foregroundStyle(.white)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.horizontal, 24).padding(.top, 8)
        Spacer(minLength: 0)
      }
      .background(.white)
    }
  }

  private func field(_ title: String, _ value: String, isActive: Bool) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.footnote.weight(.medium)).foregroundStyle(.secondary)
      HStack(spacing: 2) {
        Text(value).font(.body.weight(.medium)).foregroundStyle(.black)
        if isActive { Rectangle().fill(Color.codActionBackground).frame(width: 2, height: 21) }
      }
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).frame(height: 46)
      .overlay {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .strokeBorder(isActive ? Color.codActionBackground : Color(white: 0.82), lineWidth: isActive ? 2 : 1)
      }
    }
  }
}

/// The part cropped out of the booking email.
private struct BookingPicture: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Your flight is booked").font(.subheadline.weight(.semibold)).foregroundStyle(.black)
      HStack(spacing: 8) {
        Text("SFO"); Image(systemName: "airplane").font(.footnote); Text("JFK")
        Spacer()
        Text("Fri 9:05 AM").font(.footnote).foregroundStyle(.secondary)
      }
      .font(.headline).foregroundStyle(.black)
      Divider()
      HStack {
        Text("Confirmation").font(.footnote).foregroundStyle(.secondary)
        Spacer()
        Text("QX7R2M").font(.title3.weight(.bold)).monospaced().foregroundStyle(.black)
      }
    }
    .padding(14).frame(width: 248)
    .background(Color(red: 1, green: 0.985, blue: 0.95))
  }
}

/// Taking notes on a video that keeps playing.
private struct NotesScreen: View {
  var body: some View {
    PictureCanvas(background: .white) {
      VStack(alignment: .leading, spacing: 0) {
        StatusBar(time: "9:41")
        VStack(alignment: .leading, spacing: 12) {
          Text("Pond ideas").font(.title.weight(.bold))
          ForEach(["Start with two or three koi", "Dark stones on the bottom", "Lily pads for shade"], id: \.self) { line in
            HStack(spacing: 10) {
              Circle().fill(.black).frame(width: 5, height: 5)
              Text(line).font(.body)
            }
          }
          HStack(spacing: 10) {
            Circle().fill(.black).frame(width: 5, height: 5)
            Text("Keep the water mov").font(.body)
            Rectangle().fill(Color.codActionBackground).frame(width: 2, height: 20).padding(.leading, -9)
          }
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 24).padding(.top, 8)
        Spacer(minLength: 0)
      }
      .background(.white)
    }
  }
}

/// From the Float tab to a window that stays put while the app under it changes.
struct ThreeStepsPicture: View {
  var body: some View {
    PictureCanvas {
      VStack(spacing: 12) {
        step(1, "Tap a picture or tool") {
          HStack(spacing: 8) {
            Image("ExampleLake").resizable().scaledToFill().frame(width: 70, height: 66)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            ToolPreview(setup: .init(kind: .countdown), isLive: false).frame(width: 70, height: 66)
              .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
        step(2, "Tap Float, or crop a part") {
          VStack(spacing: 6) {
            button("Float", "pip.enter", Color.codActionBackground)
            button("Crop", "crop", Color.white.opacity(0.16))
          }
        }
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 12) {
            number(3)
            Text("Use any app. It stays on top.").font(.body.weight(.semibold)).foregroundStyle(.white)
          }
          HStack(alignment: .top, spacing: 12) {
            phone("Messages") { chat }
            phone("Web") { article }
            phone("Maps") { map }
          }
        }
        .padding(14)
        .background(Color.introCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
      }
      .padding(.horizontal, 18)
      .environment(\.colorScheme, .light)
    }
  }

  private func number(_ value: Int) -> some View {
    Text("\(value)").font(.title2.weight(.bold)).monospacedDigit().foregroundStyle(.white.opacity(0.6)).frame(width: 20)
  }

  private func step<Picture: View>(_ value: Int, _ title: String, @ViewBuilder picture: () -> Picture) -> some View {
    HStack(spacing: 12) {
      number(value)
      Text(title).font(.body.weight(.semibold)).foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      picture().frame(width: 148)
    }
    .padding(.horizontal, 14).frame(height: 94)
    .background(Color.introCard, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
  }

  private func button(_ title: String, _ icon: String, _ fill: Color) -> some View {
    Label(title, systemImage: icon).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
      .frame(width: 148, height: 34)
      .background(fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
  }

  /// The window has the same picture, size and place on every one.
  private func phone<Screen: View>(_ name: String, @ViewBuilder screen: () -> Screen) -> some View {
    VStack(spacing: 6) {
      screen()
        .frame(width: 88, height: 118, alignment: .top)
        .background(.white)
        .overlay(alignment: .bottomTrailing) {
          Image("ExampleLake").resizable().scaledToFill().frame(width: 62, height: 40)
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .shadow(color: .black.opacity(0.45), radius: 5, y: 3)
            .padding(6)
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
      Text(name).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85))
    }
    .frame(maxWidth: .infinity)
  }

  private var chat: some View {
    VStack(spacing: 6) {
      bubble(48, .leading); bubble(38, .trailing); bubble(56, .leading); bubble(44, .trailing); bubble(50, .leading)
    }
    .padding(9)
  }

  private func bubble(_ width: Double, _ edge: Alignment) -> some View {
    Capsule().fill(edge == .leading ? Color(white: 0.87) : Color.codActionBackground).frame(width: width, height: 11)
      .frame(maxWidth: .infinity, alignment: edge)
  }

  private var article: some View {
    VStack(alignment: .leading, spacing: 6) {
      Capsule().fill(Color(white: 0.92)).frame(height: 12)
      Image("ExampleDunes").resizable().scaledToFill().frame(width: 70, height: 30)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
      ForEach([66.0, 70, 52, 68, 60], id: \.self) { Capsule().fill(Color(white: 0.84)).frame(width: $0, height: 4) }
    }
    .padding(9)
  }

  private var map: some View {
    ZStack {
      Color(red: 0.90, green: 0.94, blue: 0.88)
      Path { path in
        path.move(to: .init(x: 0, y: 34)); path.addLine(to: .init(x: 88, y: 58))
        path.move(to: .init(x: 26, y: 0)); path.addLine(to: .init(x: 40, y: 132))
        path.move(to: .init(x: 70, y: 0)); path.addLine(to: .init(x: 62, y: 132))
      }
      .stroke(.white, lineWidth: 7)
      Path { path in
        path.move(to: .init(x: 29, y: 24)); path.addLine(to: .init(x: 32, y: 43)); path.addLine(to: .init(x: 66, y: 52))
      }
      .stroke(Color.codActionBackground, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
      Image(systemName: "mappin.circle.fill").font(.subheadline).foregroundStyle(.white, .red).position(x: 66, y: 48)
    }
  }
}

/// One window for each kind of thing Cod floats. The video and the script move.
struct EverythingPicture: View {
  let isShown: Bool

  var body: some View {
    PictureCanvas {
      LazyVGrid(columns: Array(repeating: GridItem(.fixed(150), spacing: 16), count: 2), spacing: 12) {
        window("Photos") { photo("ExampleLake") }
        window("Videos and GIFs") { ExampleVideo(plays: isShown) }
        window("PDFs and documents") { page }
        window("Notes and scripts") { ScrollingScript(isShown: isShown, fontSize: 10) }
        window("Timers and clocks") { tool(.countdown) }
        window("World Clock") { tool(.worldClock) }
        window("Web videos") { browser }
        window("Battery and network") { tool(.system) }
      }
      .environment(\.colorScheme, .light)
    }
  }

  private var page: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Text("Trip plan").font(.caption.weight(.bold)).foregroundStyle(.black)
        Spacer()
        Text("PDF").font(.caption2.weight(.bold)).foregroundStyle(.white)
          .padding(.horizontal, 5).padding(.vertical, 1).background(.red, in: RoundedRectangle(cornerRadius: 4))
      }
      ForEach([110.0, 98, 106, 64], id: \.self) { Capsule().fill(Color(white: 0.8)).frame(width: $0, height: 4) }
    }
    .padding(.horizontal, 12).frame(maxWidth: .infinity, maxHeight: .infinity).background(.white)
  }

  /// A video partway through on a web page.
  private var browser: some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        Image(systemName: "lock.fill")
        Text("dunes.example")
      }
      .font(.system(size: 8, weight: .medium)).foregroundStyle(Color(white: 0.35))
      .frame(maxWidth: .infinity).frame(height: 13).background(Color(white: 0.9), in: Capsule())
      .padding(.horizontal, 10).frame(height: 19).background(.white)
      photo("ExampleDunes").frame(height: 56).clipped()
        .overlay(alignment: .bottom) {
          Capsule().fill(.white.opacity(0.5)).frame(height: 3)
            .overlay(alignment: .leading) { Capsule().fill(.red).frame(width: 52) }
            .padding(6)
        }
    }
  }

  private func photo(_ name: String) -> some View {
    Color.clear.overlay { Image(name).resizable().scaledToFill() }.clipped()
  }
  private func tool(_ kind: FloatingToolKind) -> some View { ToolPreview(setup: .init(kind: kind), isLive: false) }

  /// Nothing sits behind the content, so no lighter edge shows at its corners.
  private func window<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
    VStack(spacing: 5) {
      content().frame(width: 134, height: 75)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
      Text(title).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).fixedSize()
    }
  }
}

/// A teleprompter window. The script moves while its page is on screen.
private struct ScrollingScript: View {
  let isShown: Bool
  let fontSize: Double
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var started = Date.now

  private static let script = """
    Good morning, and thanks for having me.

    Today I want to show you three small changes that saved our team a full day every week.

    First, we stopped sending status emails. Everyone writes one line in a shared note instead.

    Second, we cut our longest meeting in half.

    """

  var body: some View {
    TimelineView(.animation(paused: !isShown || reduceMotion)) { tick in
      let lines = Text(Self.script).font(.system(size: fontSize, weight: .medium)).foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .topLeading).fixedSize(horizontal: false, vertical: true)
      // The window keeps its size; the script is as tall as it needs.
      Color(white: 0.13).overlay(alignment: .top) {
        // Two copies, so the end runs into the start.
        VStack(spacing: 0) { lines; lines }
          .modifier(Scroll(
            seconds: reduceMotion ? 0 : max(0, tick.date.timeIntervalSince(started) - 1), speed: fontSize, top: fontSize * 0.7))
          .padding(.horizontal, fontSize * 0.8)
      }
    }
    .clipped()
    .onChange(of: isShown) { _, shown in if shown { started = .now } }
  }

  /// Moves up at reading speed and starts over after one copy.
  private struct Scroll: ViewModifier {
    let seconds: Double
    let speed: Double
    let top: Double
    @State private var height = 1.0
    func body(content: Content) -> some View {
      content
        .background { GeometryReader { space in Color.clear.onAppear { height = space.size.height / 2 } } }
        .offset(y: top - (seconds * speed).truncatingRemainder(dividingBy: height))
    }
  }
}

/// Every way to start a float: a double tap on a real iPhone, then the rest.
struct AnywherePicture: View {
  let isShown: Bool

  var body: some View {
    PictureCanvas {
      HStack(spacing: 12) {
        BackTapPicture(isShown: isShown)
          .frame(width: 154, height: 408)
          .overlay(alignment: .bottom) {
            Text("Double-tap the back").font(.footnote.weight(.semibold)).foregroundStyle(.white)
              .padding(.top, 30).padding(.bottom, 12).frame(maxWidth: .infinity)
              .background(.linearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom))
          }
          .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        VStack(spacing: 8) {
          way("square.and.arrow.up", "Share a photo")
          way("mic.fill", "“Hey Siri, float Stopwatch with Cod”")
          way("button.programmable", "Press the Action Button")
          way("switch.2", "Control Center")
          way("square.grid.2x2", "Home Screen widget")
          way("wave.3.right", "Tap an NFC sticker")
          way("clock.badge.checkmark", "Any automation")
        }
        .frame(height: 408)
      }
      .padding(.horizontal, 12)
    }
  }

  private func way(_ icon: String, _ title: String) -> some View {
    HStack(spacing: 10) {
      Image(systemName: icon).font(.body.weight(.medium)).frame(width: 26)
      Text(title).font(.footnote.weight(.semibold)).lineLimit(3).minimumScaleFactor(0.85)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 10).frame(maxHeight: .infinity)
    .background(Color.introCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

/// The back of a real iPhone, with two rings where it's tapped. The rings play
/// one double tap when the page appears. Photo: George Lyamin on Unsplash.
struct BackTapPicture: View {
  let isShown: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private enum Tap: CaseIterable { case rest, first, lift, second, end }

  var body: some View {
    // A photo fills its space, unlike the drawn pictures.
    GeometryReader { geometry in
      Image("BackTapPhone").resizable().frame(width: 400, height: 440)
        .overlay {
          if reduceMotion { rings(.rest) } else {
            PhaseAnimator(Tap.allCases, trigger: isShown) { rings($0) } animation: { _ in .easeOut(duration: 0.28) }
          }
        }
        .scaleEffect(max(geometry.size.width / 400, geometry.size.height / 440))
        .frame(width: geometry.size.width, height: geometry.size.height)
        .clipped()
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
    .offset(y: 46)
  }
}

/// What's free beside what Pro adds.
struct ProPicture: View {
  private struct Row { let title: String; let isFree: Bool }
  private let rows: [Row] = [
    .init(title: "Photos and cropping", isFree: true),
    .init(title: "Timer, Stopwatch, Clock", isFree: true),
    .init(title: "Back Tap, Safari Video", isFree: true),
    .init(title: "Videos and GIFs", isFree: false),
    .init(title: "PDFs, Word and Excel", isFree: false),
    .init(title: "Notes and teleprompter", isFree: false),
    .init(title: "Pomodoro, cities, speed", isFree: false),
    .init(title: "Sets of photos", isFree: false),
    .init(title: "One-tap saved cards", isFree: false),
  ]

  var body: some View {
    PictureCanvas {
      VStack(spacing: 0) {
        HStack(spacing: 0) {
          Spacer()
          Text("Free").frame(width: 60).foregroundStyle(.white.opacity(0.7))
          Text("Pro").frame(width: 68)
        }
        .font(.headline).frame(height: 48)
        ForEach(rows, id: \.title) { row in
          HStack(spacing: 0) {
            Text(row.title).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.85)
              .frame(maxWidth: .infinity, alignment: .leading)
            Group {
              if row.isFree { Image(systemName: "checkmark").foregroundStyle(.white.opacity(0.7)) }
              else { Capsule().fill(.white.opacity(0.25)).frame(width: 12, height: 2) }
            }
            .frame(width: 60)
            Image(systemName: "checkmark").frame(width: 68)
          }
          .font(.body.weight(.bold))
          .frame(height: 41)
          .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.1)).frame(height: 1) }
        }
      }
      .foregroundStyle(.white)
      .background(alignment: .trailing) {
        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.codActionBackground).frame(width: 68)
      }
      .padding(.horizontal, 22)
    }
  }
}
