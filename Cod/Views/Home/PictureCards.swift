import SwiftUI

/// Four pictures: the latest screenshot, the newest photo or video, and beside
/// them the second newest above See all. Tapping one opens it, to float or crop.
struct PictureRow: View {
  @ObservedObject var photos: HomePhotos
  let height: CGFloat
  let playsClips: Bool
  let onOpen: (HomePhoto) -> Void
  let onScreenshot: () -> Void
  let onChoose: () -> Void

  private let gap: CGFloat = 4

  var body: some View {
    GeometryReader { space in
      let width = space.size.width - gap * 2
      HStack(spacing: gap) {
        screenshot.frame(width: width * 0.37)
        newest.frame(maxWidth: .infinity)
        VStack(spacing: gap) {
          second
          seeAll
        }
        .frame(width: width * 0.26)
      }
    }
    .frame(height: height)
    .modifier(PictureFrame())
  }

  private var showsOwn: Bool { photos.isShowingOwn && !photos.recent.isEmpty }

  // MARK: Pictures

  private var screenshot: some View {
    let isMissing = photos.isShowingOwn && photos.screenshot == nil
    return Button(action: onScreenshot) {
      // The top of a screenshot says the most about it.
      PreviewPicture(
        image: photos.isShowingOwn ? photos.screenshot?.image : UIImage(named: "ExampleScreenshot"),
        plays: false, alignment: .top)
        .overlay {
          if isMissing { Image(systemName: "camera.viewfinder").font(.title3).foregroundStyle(.secondary) }
        }
        .overlay(alignment: .bottom) { PictureLabel(text: isMissing ? "No screenshots yet" : "Latest screenshot") }
        .contentShape([.interaction, .accessibility], Rectangle())
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityLabel("Latest Screenshot")
    .accessibilityIdentifier("latest-screenshot")
  }

  @ViewBuilder private var newest: some View {
    if showsOwn { slot(0) } else { example("ExampleKoi", clip: .example) }
  }

  @ViewBuilder private var second: some View {
    if !showsOwn { example("ExampleLake") } else if photos.recent.count > 1 { slot(1) }
  }

  private func slot(_ index: Int) -> some View {
    let photo = photos.recent[index]
    // One moving picture at a time.
    let plays = photo.id == photos.recent.first(where: \.isVideo)?.id
    return Button { onOpen(photo) } label: {
      PreviewPicture(
        image: photo.image, clip: photo.isVideo ? .asset(photo.asset) : nil, plays: playsClips && plays)
        .overlay(alignment: .topTrailing) {
          if photo.isVideo {
            Text(photo.durationText)
              .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
              .padding(.horizontal, 6).padding(.vertical, 3)
              .background(.black.opacity(0.6), in: Capsule())
              .padding(6)
              .dynamicTypeSize(...DynamicTypeSize.accessibility1)
          }
        }
        .contentShape([.interaction, .accessibility], Rectangle())
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityLabel("Open \(name(of: photo))")
    .accessibilityIdentifier("home-photo-\(index + 1)")
  }

  private func name(of photo: HomePhoto) -> String {
    let date = photo.asset.creationDate.map { " from \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
    return photo.isVideo ? "video\(date), \(photo.durationText)" : "photo\(date)"
  }

  /// Cod's own pictures. They stand for the library, so they open it.
  private func example(_ name: String, clip: LoopingClip.Source? = nil) -> some View {
    Button(action: onChoose) { PreviewPicture(image: UIImage(named: name), clip: clip, plays: playsClips) }
      .buttonStyle(PicturePressStyle())
      // See all does the same.
      .accessibilityHidden(true)
  }

  // MARK: See all

  private var seeAll: some View {
    let roll = showsOwn ? photos.roll : ExampleRoll.pictures
    return Button(action: onChoose) {
      Group {
        if let columns = RollMosaic.columns(for: roll.count) {
          RollMosaic(pictures: roll, columns: columns)
            .overlay(alignment: .bottom) { PictureLabel(text: "See all") }
        } else {
          // Too few pictures to look like a library.
          VStack(spacing: 6) {
            Image(systemName: "photo.on.rectangle.angled").font(.title3.weight(.medium)).foregroundStyle(Color.accentColor)
            Text("See all").font(.footnote.weight(.semibold)).foregroundStyle(.primary)
              .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
          }
          .dynamicTypeSize(...DynamicTypeSize.accessibility1)
          .padding(4)
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .background(Color.codCard)
        }
      }
      .contentShape([.interaction, .accessibility], Rectangle())
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityLabel("Choose Photos or Videos")
    .accessibilityHint("Choose one to float or crop, or several photos for an image set.")
    .accessibilityIdentifier("choose-photo")
  }
}

/// A short name over the bottom of a picture.
private struct PictureLabel: View {
  let text: String
  var body: some View {
    Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.white)
      .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
      .padding(.horizontal, 4).padding(.top, 24).padding(.bottom, 7)
      .frame(maxWidth: .infinity)
      .background(LinearGradient(colors: [.clear, .black.opacity(0.7)], startPoint: .top, endPoint: .center))
      .allowsHitTesting(false)
  }
}

/// Tiny square pictures, like the Photos app zoomed out.
struct RollMosaic: View {
  let pictures: [UIImage]
  let columns: Int

  nonisolated static let most = 9
  /// Three by three, two by two with fewer, none with too few.
  nonisolated static func columns(for count: Int) -> Int? { count >= most ? 3 : count >= 4 ? 2 : nil }

  var body: some View {
    VStack(spacing: 1.5) {
      ForEach(0..<columns, id: \.self) { row in
        HStack(spacing: 1.5) {
          ForEach(0..<columns, id: \.self) { column in
            Color(.secondarySystemFill)
              .overlay { Image(uiImage: pictures[row * columns + column]).resizable().scaledToFill() }
              .clipped()
          }
        }
      }
    }
    .accessibilityHidden(true)
  }
}

/// Small pieces of Cod's example pictures, for See all without photo access.
@MainActor
private enum ExampleRoll {
  static let pictures: [UIImage] = {
    let names = ["ExampleLake", "ExampleKoi", "ExampleDunes", "ExampleScreenshot"]
    let sources = names.compactMap { UIImage(named: $0)?.preparingThumbnail(of: CGSize(width: 400, height: 400))?.cgImage }
    guard sources.count == names.count else { return [] }
    // Which picture, then where in it and how much of its shorter side.
    let pieces: [(Int, Double, Double, Double)] = [
      (2, 0.2, 0.9, 0.7), (1, 0.3, 0.4, 0.6), (3, 0.5, 0, 0.9), (1, 0.7, 0.8, 0.5), (0, 0.8, 0.25, 0.4), (2, 0.5, 0, 0.8),
      (0, 0.2, 1, 0.5), (3, 0.4, 0.7, 0.8), (1, 0.5, 0.5, 1),
    ]
    return pieces.compactMap { index, x, y, part in
      let source = sources[index], side = Double(min(source.width, source.height)) * part
      let area = CGRect(x: (Double(source.width) - side) * x, y: (Double(source.height) - side) * y, width: side, height: side)
      return source.cropping(to: area.integral).map { UIImage(cgImage: $0) }
    }
  }()
}

/// Shown while Cod's examples stand in for the person's own pictures.
struct OwnPhotosRow: View {
  let canAsk: Bool
  let onAllow: () -> Void
  let onDismiss: () -> Void

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text("These are examples").font(.subheadline.weight(.semibold))
        Text("Allow Full Photos Access to see your own here. They stay on this iPhone.")
          .font(.footnote).foregroundStyle(.secondary)
        Button(canAsk ? "Allow Photos" : "Open Settings", action: onAllow)
          .font(.subheadline.weight(.semibold)).buttonStyle(.borderless)
          .frame(minHeight: 44)
          .accessibilityIdentifier("allow-home-photos")
      }
      Spacer(minLength: 0)
      Button(action: onDismiss) {
        Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
          .frame(width: 44, height: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Keep examples")
      .accessibilityIdentifier("keep-example-photos")
    }
  }
}

struct PictureFrame: ViewModifier {
  var radius: CGFloat = 16
  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    content.clipShape(shape)
      .overlay { shape.strokeBorder(Color.primary.opacity(0.12), lineWidth: 1).allowsHitTesting(false) }
      .contentShape(shape)
  }
}

struct PicturePressStyle: ButtonStyle {
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .overlay { Color.black.opacity(configuration.isPressed ? 0.18 : 0).allowsHitTesting(false) }
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
      .opacity(isEnabled ? 1 : 0.5)
      .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
  }
}
