import SwiftUI

/// Tap a picture to float it. The smaller Crop button changes it first.
struct ScreenshotCard: View {
  @ObservedObject var photos: HomePhotos
  let height: CGFloat
  let onFloat: () -> Void
  let onCrop: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Button(action: onFloat) {
        // The top of a screenshot says the most about it.
        PreviewPicture(
          image: photos.isShowingOwn ? photos.screenshot?.image : UIImage(named: "ExampleScreenshot"),
          plays: false, alignment: .top)
          .overlay {
            if photos.isShowingOwn, photos.screenshot == nil {
              Text("No screenshots yet").font(.footnote).foregroundStyle(.secondary).padding(8)
            }
          }
          .frame(height: height)
          .modifier(PictureFrame())
      }
      .buttonStyle(PicturePressStyle())
      .accessibilityLabel("Float Latest Screenshot")
      .accessibilityIdentifier("float-latest-screenshot")
      .overlay(alignment: .bottomTrailing) {
        Button(action: onCrop) { CropChip() }
          .buttonStyle(.plain)
          .accessibilityLabel("Crop Latest Screenshot")
          .accessibilityIdentifier("crop-latest-screenshot")
      }
      Button(action: onFloat) {
        Text("Latest screenshot").font(.subheadline.weight(.semibold))
          .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHidden(true)
    }
  }
}

/// The newest video and two newest photos. Each one floats when tapped; the
/// title opens the whole library, where several can be chosen at once.
struct LibraryCard: View {
  @ObservedObject var photos: HomePhotos
  let height: CGFloat
  let playsClips: Bool
  let onFloat: (HomePhoto) -> Void
  let onCropItem: (HomePhoto) -> Void
  let onChoose: () -> Void
  let onCrop: () -> Void

  private let gap: CGFloat = 4

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Group {
        if photos.isShowingOwn, photos.main != nil { ownPictures } else { examples }
      }
      .frame(height: height)
      .modifier(PictureFrame())
      .overlay(alignment: .bottomTrailing) {
        Button(action: onCrop) { CropChip() }
          .buttonStyle(.plain)
          .accessibilityLabel("Crop Photo")
          .accessibilityHint("Choose a photo, then crop it")
          .accessibilityIdentifier("crop-photo")
      }
      Button(action: onChoose) {
        HStack(spacing: 4) {
          Text("Photos & videos").font(.subheadline.weight(.semibold))
          Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel("Choose Photos or Videos")
      .accessibilityHint("One floats by itself. Several photos become an image set.")
      .accessibilityIdentifier("choose-photo")
    }
  }

  private var ownPictures: some View {
    HStack(spacing: gap) {
      if !photos.others.isEmpty {
        VStack(spacing: gap) {
          ForEach(Array(photos.others.enumerated()), id: \.element.id) { index, photo in
            slot(photo, identifier: "home-photo-\(index + 1)")
          }
        }
        .frame(width: height * 0.32)
      }
      if let main = photos.main { slot(main, identifier: "home-photo-main") }
    }
  }

  private func slot(_ photo: HomePhoto, identifier: String) -> some View {
    Button { onFloat(photo) } label: {
      PreviewPicture(
        image: photo.image, clip: photo.isVideo ? .asset(photo.asset) : nil,
        // One moving picture at a time.
        plays: playsClips && photo.id == photos.main?.id)
        .overlay(alignment: .topTrailing) {
          if photo.isVideo {
            Text(photo.durationText)
              .font(.caption2.weight(.semibold)).monospacedDigit().foregroundStyle(.white)
              .padding(.horizontal, 6).padding(.vertical, 3)
              .background(.black.opacity(0.6), in: Capsule())
              .padding(6)
          }
        }
    }
    .buttonStyle(PicturePressStyle())
    .contextMenu {
      Button("Float", systemImage: "pip.enter") { onFloat(photo) }
      if !photo.isVideo { Button("Crop", systemImage: "crop") { onCropItem(photo) } }
    }
    .accessibilityLabel(label(for: photo))
    .accessibilityIdentifier(identifier)
  }

  private func label(for photo: HomePhoto) -> String {
    let date = photo.asset.creationDate.map { " from \($0.formatted(date: .abbreviated, time: .shortened))" } ?? ""
    return photo.isVideo ? "Float video\(date), \(photo.durationText)" : "Float photo\(date)"
  }

  /// Cod's own pictures. They stand for the library, so they open it.
  private var examples: some View {
    Button(action: onChoose) {
      HStack(spacing: gap) {
        VStack(spacing: gap) {
          PreviewPicture(image: UIImage(named: "ExampleLake"), plays: false)
          PreviewPicture(image: UIImage(named: "ExampleDunes"), plays: false)
        }
        .frame(width: height * 0.32)
        PreviewPicture(image: UIImage(named: "ExampleKoi"), clip: .example, plays: playsClips)
      }
    }
    .buttonStyle(PicturePressStyle())
    .accessibilityHidden(true)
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

private struct CropChip: View {
  var body: some View {
    HStack(spacing: 5) { Image(systemName: "crop"); Text("Crop") }
      .font(.footnote.weight(.semibold)).foregroundStyle(.white)
      .padding(.horizontal, 10).frame(minHeight: 30)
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
