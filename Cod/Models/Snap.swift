import CoreGraphics
import Foundation

/// A single captured snippet. The image bytes live on disk next to the index;
/// this struct is only the metadata that gets serialized into `index.json`.
struct Snap: Identifiable, Codable, Hashable {
    enum Origin: String, Codable {
        case screenshot
        case imported
        case pasted
        case shared
        case unknown

        var label: String {
            switch self {
            case .screenshot: return "Screenshot"
            case .imported: return "Imported"
            case .pasted: return "Pasted"
            case .shared: return "Shared"
            case .unknown: return "Capture"
            }
        }

        var systemImage: String {
            switch self {
            case .screenshot: return "iphone.gen3"
            case .imported: return "photo"
            case .pasted: return "doc.on.clipboard"
            case .shared: return "square.and.arrow.up"
            case .unknown: return "square.dashed"
            }
        }
    }

    var id: UUID = UUID()
    var createdAt: Date = Date()
    var pixelWidth: Int
    var pixelHeight: Int
    var origin: Origin = .unknown

    /// Cached OCR result, filled in lazily the first time text is requested.
    var recognizedText: String?
    /// Cached barcode/QR payloads found in the snippet.
    var barcodes: [String] = []
    // Optional on disk so indexes written before favorites decode unchanged.
    var favorite: Bool? = nil
    var favoriteOrder: Int? = nil
    var videoExtension: String? = nil
    /// Set when the item is floated again from Recents; nil means never reused.
    var lastUsedAt: Date? = nil
    /// When this item was last captured or floated, for Recents ordering.
    var usedAt: Date { lastUsedAt ?? createdAt }
    // Added in build 37: a video's last speed and section, so floating it
    // again from Recents plays it the same way.
    var videoSpeed: Float? = nil
    var videoSectionStart: Double? = nil
    var videoSectionEnd: Double? = nil
    /// The Pro feature floating this image needs, by name, for a crop that
    /// came from a PDF page. Added in build 38.
    var requiredFeatureName: String? = nil
    var isVideo: Bool { videoExtension != nil }
    var videoFilename: String? {
        guard let ext = videoExtension, ["mp4", "mov", "m4v"].contains(ext) else { return nil }
        return "\(id.uuidString).\(ext)"
    }
    var isFavorite: Bool {
        get { favorite ?? false }
        set { favorite = newValue }
    }

    var imageFilename: String { "\(id.uuidString).png" }
    var thumbnailFilename: String { "\(id.uuidString)-thumb.jpg" }

    var pixelSize: CGSize { CGSize(width: pixelWidth, height: pixelHeight) }

    var dimensionLabel: String { "\(pixelWidth) × \(pixelHeight)" }

    var hasText: Bool {
        guard let recognizedText else { return false }
        return !recognizedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
