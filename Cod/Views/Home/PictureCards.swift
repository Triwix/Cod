import SwiftUI

/// The three newest photos and videos, newest and largest first, then a button
/// to the whole library. Tap one to float it, or its Crop button to crop it.
struct LibraryGrid: View {
  @ObservedObject var photos: HomePhotos
  let height: CGFloat
  let playsClips: Bool
  let onFloat: (HomePhoto) -> Void
  let onCropItem: (HomePhoto) -> Void
  let onChoose: () -> Void
  /// Chooses any photo from the library, then crops it.
  let onCrop: () -> Void
  @Environment(\.dynamicTypeSize) private var textSize

  private let gap: CGFloat = 4

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      GeometryReader { space in
        // Half, a quarter and a quarter.
        let side = (space.size.width - gap * 2) / 4
        HStack(spacing: gap) {
          if photos.isShowingOwn, !photos.recent.isEmpty { ownPictures(side: side) } else { examples(side: side) }
          seeAll.frame(width: side)
        }
      }
      .frame(height: height)
      .modifier(PictureFrame())
      caption
    }
  }

  private var seeAll: some View {
    Button(action: onChoose) {
      VStack(spacing: 6) {
        Image(systemName: "photo.on.rectangle.angled").font(.title3.weight(.medium)).foregroundStyle(Color.accentColor)
        Text("See all").font(.footnote.weight(.semibold)).foregroundStyle(.primary)
          .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6)
      }
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
      .padding(4)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.codCard)
      .contentShape(Rectangle())
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityLabel("Choose Photos or Videos")
    .accessibilityHint("One floats by itself. Several photos become an image set.")
    .accessibilityIdentifier("choose-photo")
  }

  private var caption: some View {
    let layout = textSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 8))
    return layout {
      Text("Photos & videos").font(.subheadline.weight(.semibold))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button(action: onCrop) {
        Text("Crop another photo").font(.footnote).foregroundStyle(Color.accentColor)
          .frame(minHeight: 44).contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHint("Choose a photo, then crop it")
      .accessibilityIdentifier("crop-photo")
    }
    .frame(minHeight: 44)
  }

  @ViewBuilder private func ownPictures(side: CGFloat) -> some View {
    // One moving picture at a time.
    let moving = photos.recent.first(where: \.isVideo)?.id
    if let main = photos.recent.first {
      slot(main, index: 0, plays: main.id == moving).frame(maxWidth: .infinity)
    }
    if photos.recent.count > 1 {
      VStack(spacing: gap) {
        ForEach(Array(photos.recent.enumerated().dropFirst()), id: \.element.id) { index, photo in
          slot(photo, index: index, plays: photo.id == moving)
        }
      }
      .frame(width: side)
    }
  }

  private func slot(_ photo: HomePhoto, index: Int, plays: Bool) -> some View {
    Button { onFloat(photo) } label: {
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
    .accessibilityLabel("Float \(name(of: photo))")
    .accessibilityIdentifier("home-photo-\(index + 1)")
    .overlay(alignment: .bottomTrailing) {
      Button { onCropItem(photo) } label: { CropChip(showsTitle: index == 0) }
        .buttonStyle(.plain)
        .accessibilityLabel("Crop \(name(of: photo))")
        .accessibilityIdentifier("crop-home-photo-\(index + 1)")
    }
  }

  private func name(of photo: HomePhoto) -> String {
    let date = photo.asset.creationDate.map { " from \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
    return photo.isVideo ? "video\(date), \(photo.durationText)" : "photo\(date)"
  }

  /// Cod's own pictures. They stand for the library, so they open it.
  @ViewBuilder private func examples(side: CGFloat) -> some View {
    example("ExampleKoi", clip: .example, showsTitle: true).frame(maxWidth: .infinity)
    VStack(spacing: gap) {
      example("ExampleLake")
      example("ExampleDunes")
    }
    .frame(width: side)
  }

  private func example(_ name: String, clip: LoopingClip.Source? = nil, showsTitle: Bool = false) -> some View {
    Button(action: onChoose) { PreviewPicture(image: UIImage(named: name), clip: clip, plays: playsClips) }
      .buttonStyle(PicturePressStyle())
      .overlay(alignment: .bottomTrailing) {
        Button(action: onCrop) { CropChip(showsTitle: showsTitle) }.buttonStyle(.plain)
      }
      // See all and Crop another photo do the same.
      .accessibilityHidden(true)
  }
}

/// Tap to float the latest screenshot. The smaller Crop button crops it first.
struct ScreenshotRow: View {
  @ObservedObject var photos: HomePhotos
  let onFloat: () -> Void
  let onCrop: () -> Void
  @ScaledMetric(relativeTo: .subheadline) private var side = 84.0

  var body: some View {
    Button(action: onFloat) {
      HStack(spacing: 12) {
        // The top of a screenshot says the most about it.
        PreviewPicture(
          image: photos.isShowingOwn ? photos.screenshot?.image : UIImage(named: "ExampleScreenshot"),
          plays: false, alignment: .top)
          .overlay {
            if photos.isShowingOwn, photos.screenshot == nil {
              Image(systemName: "camera.viewfinder").font(.title3).foregroundStyle(.secondary)
            }
          }
          .frame(width: min(side, 120), height: min(side, 120))
        VStack(alignment: .leading, spacing: 2) {
          Text("Latest screenshot").font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
          Text(detail).font(.footnote).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading).minimumScaleFactor(0.7)
        Spacer(minLength: 84)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Color.codCard)
      .modifier(PictureFrame())
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityLabel("Float Latest Screenshot")
    .accessibilityIdentifier("float-latest-screenshot")
    .overlay(alignment: .trailing) {
      Button(action: onCrop) { CropChip(showsTitle: true) }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel("Crop Latest Screenshot")
        .accessibilityIdentifier("crop-latest-screenshot")
    }
  }

  private var detail: String {
    guard photos.isShowingOwn else { return "Tap to float" }
    guard let screenshot = photos.screenshot else { return "No screenshots yet" }
    return screenshot.asset.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? "Tap to float"
  }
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

/// The word appears once, on the largest picture, to explain the icon.
private struct CropChip: View {
  let showsTitle: Bool
  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: "crop")
      if showsTitle { Text("Crop") }
    }
      .font(.footnote.weight(.semibold)).foregroundStyle(.white)
      .padding(.horizontal, showsTitle ? 10 : 0).frame(minWidth: 30, minHeight: 30)
      .background(.black.opacity(0.72), in: Capsule())
      .padding(7)
      .frame(minWidth: 44, minHeight: 44)
      .contentShape(Rectangle())
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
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
