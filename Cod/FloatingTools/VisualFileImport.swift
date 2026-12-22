import UIKit
import UniformTypeIdentifiers

enum VisualFileImport {
  static let contentTypes: [UTType] = [.image, .movie, .pdf] + DocumentImport.officeTypes + DocumentImport.textTypes
  static let maximumImageBytes = 50 * 1_024 * 1_024

  enum Content {
    case image(UIImage), video(VideoReference), pdf(PDFReference)
    /// Text from a text, Markdown or RTF file, for the Text editor. The note
    /// says when only the start of a long file was read.
    case text(String, note: String? = nil)
  }

  enum ImportError: LocalizedError, Equatable {
    case unsupported, imageTooLarge, unreadableImage, unavailable
    var errorDescription: String? {
      switch self {
      case .unsupported: return "Choose a supported image, playable video, or PDF."
      case .imageTooLarge: return "Choose an image smaller than 50 MB."
      case .unreadableImage:
        return "Cod couldn't read that image. Try exporting a PNG or JPEG copy."
      case .unavailable:
        return
          "The selected item couldn't be loaded. Open it in Photos or Files, let it finish downloading, then choose it again."
      }
    }
  }

  static func image(from data: Data?) throws -> UIImage {
    guard let data else { throw ImportError.unavailable }
    guard data.count <= maximumImageBytes else { throw ImportError.imageTooLarge }
    guard let image = ReferenceImage.decode(data) else { throw ImportError.unreadableImage }
    return image
  }

  /// Decodes picked image data off the main thread; large photos can take a
  /// noticeable moment to decode.
  static func decodedImage(from data: Data?) async throws -> UIImage {
    let image = try await Task.detached(priority: .userInitiated) { try image(from: data) }.value
    try Task.checkCancellation()
    return image
  }

  /// Not main-actor isolated: reading and decoding a PDF (up to 40 MB) or
  /// image (up to 50 MB) runs off the main thread. Callers keep their own
  /// cancellation and stale-input checks after it returns.
  static func open(_ url: URL) async throws -> Content {
    try Task.checkCancellation()
    guard url.isFileURL else { throw ImportError.unsupported }
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    let values = try url.resourceValues(forKeys: [.contentTypeKey, .fileSizeKey, .isRegularFileKey])
    guard values.isRegularFile == true,
      let type = values.contentType ?? UTType(filenameExtension: url.pathExtension)
    else { throw ImportError.unsupported }
    if type.conforms(to: .pdf) { return .pdf(try PDFReference(url: url)) }
    if type.conforms(to: .movie) { return .video(try await VideoReference.copy(from: url)) }
    if DocumentImport.isOffice(type) { return .pdf(try await DocumentImport.pdf(from: url)) }
    if DocumentImport.isText(type) {
      let text = try DocumentImport.read(at: url, type: type)
      return .text(text.text, note: text.isCutOff ? DocumentImport.cutOffNote : nil)
    }
    guard type.conforms(to: .image) else { throw ImportError.unsupported }
    guard let bytes = values.fileSize, bytes <= maximumImageBytes else {
      throw ImportError.imageTooLarge
    }
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    try Task.checkCancellation()
    if AnimatedImageImport.isAnimatedGIF(data) {
      return .video(
        try await AnimatedImageImport.video(
          data, name: url.deletingPathExtension().lastPathComponent))
    }
    return .image(try image(from: data))
  }
}
