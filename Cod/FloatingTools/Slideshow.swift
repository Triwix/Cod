import UIKit

/// Image sets: several pictures floated as one PiP window that steps through
/// them on a timer or with PiP's skip buttons. Pictures are copied into Cod's
/// Application Support folder so a set keeps working if the originals change.
enum Slideshow {
  static let maximumImages = 30
  static let intervalRange: ClosedRange<Double> = 2...120
  /// Long edge for stored slides: sharp in PiP, small on disk.
  static let storedEdge = 1_600

  enum SlideshowError: LocalizedError {
    case empty, tooMany, unreadable
    var errorDescription: String? {
      switch self {
      case .empty: return "Choose at least two images for an image set."
      case .tooMany: return "Choose up to \(Slideshow.maximumImages) images."
      case .unreadable: return "Cod couldn't read one of these images."
      }
    }
  }

  static var directory: URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return base.appendingPathComponent("Image Sets", isDirectory: true)
  }

  /// Pictures being prepared one at a time in their own folder. They only
  /// join the stored sets once all of them are ready, so a cancelled or failed
  /// import leaves nothing behind.
  final class Staged: @unchecked Sendable {
    private let folder: URL
    private(set) var names: [String] = []
    /// Width over height of each picture, in order.
    private(set) var ratios: [Double] = []
    private var isFinished = false

    init() throws {
      folder = Slideshow.stagingDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit { discard() }

    /// Writes one picture. Call from one task at a time.
    func add(_ image: UIImage, maximumEdge: Int? = Slideshow.storedEdge, quality: CGFloat = 0.9) throws {
      let bounded = maximumEdge.map {
        image.fitted(within: CGSize(width: $0, height: $0), preferredRange: .standard)
      } ?? image
      guard let data = bounded.jpegData(compressionQuality: quality) else { throw SlideshowError.unreadable }
      let name = UUID().uuidString + ".jpg"
      try data.write(to: folder.appendingPathComponent(name), options: .atomic)
      names.append(name)
      ratios.append(bounded.size.width / max(1, bounded.size.height))
    }

    /// Moves the pictures into place and returns their names, in order.
    func publish() throws -> [String] {
      defer { discard() }
      var moved: [URL] = []
      do {
        for name in names {
          let destination = Slideshow.directory.appendingPathComponent(name)
          try FileManager.default.moveItem(at: folder.appendingPathComponent(name), to: destination)
          moved.append(destination)
        }
      } catch {
        for file in moved { try? FileManager.default.removeItem(at: file) }
        throw error
      }
      return names
    }

    func discard() {
      guard !isFinished else { return }
      isFinished = true
      try? FileManager.default.removeItem(at: folder)
    }
  }

  /// The proportions most of the pictures share, so as many as possible fill
  /// the window whole. The earliest wins a tie.
  static func bestRatio(_ ratios: [Double]) -> Double? {
    let usable = ratios.filter { $0.isFinite && $0 > 0 }
    func matches(_ ratio: Double) -> Int { usable.filter { abs(log($0 / ratio)) < 0.03 }.count }
    guard let most = usable.map(matches).max() else { return nil }
    return usable.first { matches($0) == most }
  }

  /// About as many pixels as the other window shapes. Very long pictures are
  /// held to a shape a floating window can still show.
  static func canvas(ratio: Double) -> CGSize {
    let area = FloatWindowShape.wide.size.width * FloatWindowShape.wide.size.height
    let bounded = min(2.4, max(1 / 2.4, ratio))
    func even(_ value: Double) -> CGFloat { CGFloat((value / 2).rounded() * 2) }
    return CGSize(width: even((area * bounded).squareRoot()), height: even((area / bounded).squareRoot()))
  }

  static var stagingDirectory: URL { directory.appendingPathComponent("Preparing", isDirectory: true) }

  /// Stores decoded images and returns their file names, in order.
  static func store(_ images: [UIImage]) throws -> [String] {
    guard images.count >= 2 else { throw SlideshowError.empty }
    guard images.count <= maximumImages else { throw SlideshowError.tooMany }
    let staged = try Staged()
    for image in images { try staged.add(image) }
    return try staged.publish()
  }

  /// Decodes a picked photo straight to its stored size, off the main thread,
  /// so a set never holds full-size photos in memory.
  static func add(_ data: Data, to staged: Staged) async throws {
    guard data.count <= VisualFileImport.maximumImageBytes else { throw VisualFileImport.ImportError.imageTooLarge }
    try await Task.detached(priority: .userInitiated) {
      try autoreleasepool {
        guard let image = UIImage.decodedImage(data: data, maximumEdge: storedEdge) ?? ReferenceImage.decode(data)
        else { throw VisualFileImport.ImportError.unreadableImage }
        try staged.add(image)
      }
    }.value
    try Task.checkCancellation()
  }

  /// Stores rendered pages of an auto-scroll document (one or more).
  static func storePages(_ images: [UIImage]) throws -> [String] { try stagePages(images).publish() }

  static func stagePages(_ images: [UIImage]) throws -> Staged {
    guard !images.isEmpty else { throw SlideshowError.empty }
    let staged = try Staged()
    for image in images { try staged.add(image, maximumEdge: nil, quality: 0.88) }
    return staged
  }

  /// Full-size stored page (not bounded to the slide edge).
  static func page(named name: String) -> UIImage? {
    guard !name.contains("/") else { return nil }
    return UIImage(contentsOfFile: directory.appendingPathComponent(name).path)
  }

  /// At launch, nothing is floating yet, so only saved presets and Recents
  /// need their images. Anything else is left over from an earlier session.
  @MainActor static func removeUnusedAtLaunch(
    references: SavedReferenceStore = .shared, recents: RecentFloats = .shared,
    protectedDataAvailable: Bool = UIApplication.shared.isProtectedDataAvailable
  ) {
    // Nothing is being prepared yet, so these are from an interrupted import.
    try? FileManager.default.removeItem(at: stagingDirectory)
    guard let names = namesInUse(
      references: references, recents: recents, protectedDataAvailable: protectedDataAvailable)
    else { return }
    removeUnused(keeping: names)
  }

  /// Nil when either list couldn't be read in full. An empty or partial list
  /// then says nothing about which images are still needed, so none are
  /// removed until a later launch reads both.
  @MainActor static func namesInUse(
    references: SavedReferenceStore, recents: RecentFloats, protectedDataAvailable: Bool
  ) -> Set<String>? {
    guard protectedDataAvailable, references.loadError == nil, recents.isComplete else { return nil }
    let configurations = references.items.compactMap(\.tool) + recents.items.map(\.configuration)
    return Set(configurations.flatMap { $0.slideNames + $0.documentPages })
  }

  /// Removes stored sets that no saved reference or live float still uses.
  static func removeUnused(keeping names: Set<String>) {
    let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
    for file in files where !names.contains(file.lastPathComponent) && file.pathExtension == "jpg" {
      try? FileManager.default.removeItem(at: file)
    }
  }

  static func diskUsage() -> Int64 {
    let files = (try? FileManager.default.contentsOfDirectory(
      at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
    return files.reduce(0) { $0 + Int64((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
  }

  private static let cache: NSCache<NSString, UIImage> = {
    let cache = NSCache<NSString, UIImage>()
    cache.countLimit = 6
    return cache
  }()

  static func image(named name: String) -> UIImage? {
    if let hit = cache.object(forKey: name as NSString) { return hit }
    guard !name.contains("/"),
      let image = UIImage.decodedImage(at: directory.appendingPathComponent(name), maximumEdge: storedEdge)
    else { return nil }
    cache.setObject(image, forKey: name as NSString)
    return image
  }

  /// Which slide shows at a point on the set's timeline.
  static func index(elapsed: TimeInterval, interval: TimeInterval, count: Int) -> Int {
    guard count > 0 else { return 0 }
    let step = interval.isFinite && interval > 0 ? interval : 5
    let safe = elapsed.isFinite ? max(0, elapsed) : 0
    return min(count - 1, Int(safe / step))
  }
}
