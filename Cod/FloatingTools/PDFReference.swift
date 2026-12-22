import PDFKit
import UIKit

enum PDFPageSelection {
  static func index(_ input: String, count: Int) -> Int? {
    guard count > 0, let number = number(input), (1...count).contains(number) else { return nil }
    return number - 1
  }

  /// A whole number in any script's decimal digits, such as Arabic "٢". The
  /// number pad types these on phones set to those languages.
  private static func number(_ input: String) -> Int? {
    let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
    var ascii = ""
    for scalar in trimmed.unicodeScalars {
      if scalar.properties.numericType == .decimal, let value = scalar.properties.numericValue {
        ascii += String(Int(value))
      } else {
        ascii.unicodeScalars.append(scalar)
      }
    }
    return Int(ascii)
  }
}

enum PDFReferenceError: LocalizedError {
  case tooLarge, unreadable, locked, invalidPage
  var errorDescription: String? {
    switch self {
    case .tooLarge: return "Choose a PDF smaller than 40 MB."
    case .unreadable: return "Cod couldn't read that PDF. Try exporting a fresh copy."
    case .locked: return "Unlock this PDF in Files or Preview and share an unlocked copy."
    case .invalidPage: return "That page isn't in this PDF."
    }
  }
}

/// Each reference owns its PDFKit document. Render one bounded page at a time.
final class PDFReference: Identifiable {
  static let maximumBytes = 40 * 1_024 * 1_024
  let id = UUID()
  let document: PDFDocument
  let name: String
  private let data: Data
  var pageCount: Int { document.pageCount }

  init(data: Data, name: String = "PDF") throws {
    guard data.count <= Self.maximumBytes else { throw PDFReferenceError.tooLarge }
    guard let document = PDFDocument(data: data) else { throw PDFReferenceError.unreadable }
    guard !document.isLocked else { throw PDFReferenceError.locked }
    guard document.pageCount > 0 else { throw PDFReferenceError.unreadable }
    self.document = document
    self.data = data
    self.name = name
  }

  convenience init(url: URL) throws {
    let accessing = url.startAccessingSecurityScopedResource()
    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
    let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard values.isRegularFile == true, let bytes = values.fileSize,
      bytes <= Self.maximumBytes
    else { throw PDFReferenceError.tooLarge }
    try self.init(
      data: Data(contentsOf: url, options: .mappedIfSafe),
      name: url.deletingPathExtension().lastPathComponent)
  }

  static let maximumScriptCharacters = 20_000

  struct Script: Equatable {
    var text: String
    /// True when the document has more text than one script can hold.
    var isCutOff = false
    /// The last page read, counting from 1.
    var lastPage = 1
  }

  /// The PDF's text, page by page, for a teleprompter script. Empty for
  /// scans, which have pictures of text rather than text. Reads away from the
  /// main thread, from its own copy of the document because PDFKit's isn't
  /// safe to share, and stops as soon as the script is full.
  func readScript(pages: ClosedRange<Int>? = nil, limit: Int = maximumScriptCharacters) async throws -> Script {
    let data = data
    let task = Task.detached(priority: .userInitiated) { () throws -> Script in
      guard let document = PDFDocument(data: data) else { throw PDFReferenceError.unreadable }
      let last = min(document.pageCount, pages?.upperBound ?? document.pageCount)
      let first = max(1, pages?.lowerBound ?? 1)
      guard first <= last else { throw PDFReferenceError.invalidPage }
      var text = ""
      for number in first...last {
        try Task.checkCancellation()
        let page = autoreleasepool { document.page(at: number - 1)?.string ?? "" }
        let next = Self.script(fromPages: [page], limit: .max)
        guard !next.isEmpty else { continue }
        text += text.isEmpty ? next : "\n\n" + next
        if text.count > limit {
          let cut = String(text.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
          return Script(text: cut, isCutOff: true, lastPage: number)
        }
      }
      return Script(text: text, lastPage: last)
    }
    return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
  }

  /// Joins page text into paragraphs: line breaks inside a paragraph (from
  /// the page's layout) become spaces, and blank lines stay.
  static func script(fromPages pages: [String], limit: Int = 20_000) -> String {
    let text = pages.map { page in
      page.replacingOccurrences(of: "\r\n", with: "\n")
        .components(separatedBy: "\n\n")
        .map { paragraph in
          paragraph.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n\n")
    }
    .filter { !$0.isEmpty }
    .joined(separator: "\n\n")
    return String(text.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  func image(pageIndex: Int, maximumEdge: CGFloat = 1_600) throws -> UIImage {
    guard pageIndex >= 0, pageIndex < pageCount,
      let page = document.page(at: pageIndex), let cgPage = page.pageRef
    else { throw PDFReferenceError.invalidPage }
    let box = cgPage.getBoxRect(.cropBox)
    guard box.width > 0, box.height > 0, box.width.isFinite, box.height.isFinite else {
      throw PDFReferenceError.unreadable
    }
    let sideways = abs(cgPage.rotationAngle % 180) == 90
    let original = sideways ? CGSize(width: box.height, height: box.width) : box.size
    let edge = min(2_048, max(2, maximumEdge))
    let scale = edge / max(original.width, original.height)
    let size = CGSize(
      width: max(2, (original.width * scale).rounded()),
      height: max(2, (original.height * scale).rounded()))
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    format.opaque = true
    return UIGraphicsImageRenderer(size: size, format: format).image { renderer in
      UIColor.white.setFill()
      renderer.fill(CGRect(origin: .zero, size: size))
      let context = renderer.cgContext
      context.translateBy(x: 0, y: size.height)
      context.scaleBy(x: 1, y: -1)
      // CGPDFPage's fitting transform doesn't upscale a small page to
      // fill a larger raster. Apply the raster scale ourselves, then
      // use its transform only for crop-box origin and page rotation.
      context.scaleBy(x: size.width / original.width, y: size.height / original.height)
      context.concatenate(
        cgPage.getDrawingTransform(
          .cropBox, rect: CGRect(origin: .zero, size: original), rotate: 0,
          preserveAspectRatio: true))
      context.drawPDFPage(cgPage)
    }
  }
}
