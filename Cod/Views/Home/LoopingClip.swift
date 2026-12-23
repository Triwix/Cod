import AVFoundation
import Photos
import SwiftUI

/// The first few seconds of a video, repeating without sound over its still
/// picture. It plays only the picture track, so it can't interrupt music, and
/// it lets the screen lock as usual.
struct LoopingClip: UIViewRepresentable {
  enum Source: Equatable {
    case file(URL)
    /// Plays only what is already on this iPhone.
    case asset(PHAsset)

    static let example = Bundle.main.url(forResource: "ExampleKoi", withExtension: "mp4").map(Source.file)
  }

  let source: Source
  static let maximumSeconds = 4.0

  func makeUIView(context: Context) -> ClipView { ClipView() }
  func updateUIView(_ view: ClipView, context: Context) { view.play(source) }
  static func dismantleUIView(_ view: ClipView, coordinator: ()) { view.stop() }

  final class ClipView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    private var playerLayer: AVPlayerLayer? { layer as? AVPlayerLayer }
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?
    private var source: Source?
    private var loading: Task<Void, Never>?

    func play(_ source: Source) {
      guard source != self.source else { return }
      stop()
      self.source = source
      isUserInteractionEnabled = false
      loading = Task { [weak self] in
        guard let item = await Self.item(for: source), !Task.isCancelled, let self else { return }
        let player = AVQueuePlayer()
        player.isMuted = true
        player.preventsDisplaySleepDuringVideoPlayback = false
        player.allowsExternalPlayback = false
        self.looper = AVPlayerLooper(player: player, templateItem: item)
        self.player = player
        self.playerLayer?.videoGravity = .resizeAspectFill
        self.playerLayer?.player = player
        player.play()
      }
    }

    func stop() {
      loading?.cancel()
      loading = nil
      source = nil
      looper?.disableLooping()
      looper = nil
      player?.pause()
      playerLayer?.player = nil
      player = nil
    }

    private static func item(for source: Source) async -> AVPlayerItem? {
      let asset: AVAsset
      switch source {
      case .file(let url): asset = AVURLAsset(url: url)
      case .asset(let photo):
        guard let local = await localAsset(for: photo) else { return nil }
        asset = local
      }
      guard let track = try? await asset.loadTracks(withMediaType: .video).first,
        let (range, transform) = try? await track.load(.timeRange, .preferredTransform)
      else { return nil }
      let seconds = source == .example ? range.duration.seconds : min(maximumSeconds, range.duration.seconds)
      guard seconds.isFinite, seconds > 0.2 else { return nil }
      let clip = AVMutableComposition()
      guard let picture = clip.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
        (try? picture.insertTimeRange(
          CMTimeRange(start: range.start, duration: CMTime(seconds: seconds, preferredTimescale: 600)), of: track, at: .zero)) != nil
      else { return nil }
      picture.preferredTransform = transform
      return AVPlayerItem(asset: clip)
    }

    private static func localAsset(for photo: PHAsset) async -> AVAsset? {
      let options = PHVideoRequestOptions()
      options.isNetworkAccessAllowed = false
      options.deliveryMode = .fastFormat
      return await withCheckedContinuation { continuation in
        PHImageManager.default().requestAVAsset(forVideo: photo, options: options) { asset, _, _ in
          continuation.resume(returning: asset)
        }
      }
    }
  }
}

/// A still picture that becomes its looping clip while it is on screen.
struct PreviewPicture: View {
  let image: UIImage?
  var clip: LoopingClip.Source?
  let plays: Bool
  var alignment: Alignment = .center
  @State private var isVisible = false

  var body: some View {
    Color(.tertiarySystemFill)
      .overlay(alignment: alignment) {
        // A filled picture is larger than its frame. Clipping hides the
        // rest but would still let it take taps meant for its neighbors.
        if let image { Image(uiImage: image).resizable().scaledToFill().allowsHitTesting(false).accessibilityHidden(true) }
      }
      .overlay {
        if plays, isVisible, let clip { LoopingClip(source: clip) }
      }
      .clipped()
      .onAppear { isVisible = true }
      .onDisappear { isVisible = false }
      .accessibilityHidden(true)
  }
}
