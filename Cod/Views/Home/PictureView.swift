import SwiftUI

/// A chosen picture, large, with the two things to do with it. Slides up from
/// the Float tab and swipes back down.
struct PictureView: View {
  let image: UIImage
  let origin: Snap.Origin
  @EnvironmentObject private var coordinator: CaptureCoordinator
  @EnvironmentObject private var pip: PiPPinController
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    VStack(spacing: 16) {
      Image(uiImage: image).resizable().scaledToFit()
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel(origin == .screenshot ? "Your latest screenshot" : "Your picture")
        .accessibilityIdentifier("picture-preview")
      FloatOrCrop {
        Button {
          dismiss()
          coordinator.floatImmediately(image: image, origin: origin)
        } label: {
          Label("Float", systemImage: "pip.enter").frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(CodActionStyle())
        .accessibilityIdentifier("float-picture")
        Button {
          coordinator.prioritizeExplicitInput()
          dismiss()
          coordinator.restoreFloatingSelection(image, origin: origin)
        } label: {
          Label("Crop", systemImage: "crop").frame(maxWidth: .infinity, minHeight: 36)
        }
        .buttonStyle(CodActionStyle(emphasis: .secondary))
        .accessibilityHint("Float, copy, edit or read just the part you choose")
        .accessibilityIdentifier("crop-picture")
      }
      .disabled(coordinator.isWorking)
      .frame(maxWidth: 560)
    }
    .padding(.horizontal, 20).padding(.vertical, 12)
    .background(Color.codPage.ignoresSafeArea())
    .navigationTitle(origin == .screenshot ? "Screenshot" : "Picture")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
    // Picture in Picture is slow the first time, so start while they look.
    .onAppear { pip.prewarm() }
  }
}

/// Float takes most of the row and Crop the rest; stacked at large text sizes.
struct FloatOrCrop<Buttons: View>: View {
  @ViewBuilder var buttons: () -> Buttons
  @Environment(\.dynamicTypeSize) private var textSize

  var body: some View {
    let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
    layout { buttons() }
  }
}
