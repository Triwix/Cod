import Photos
import UIKit

enum PhotoLibraryService {
    enum SaveDestination: Equatable {
        case library
        case album(String)
    }

    enum ServiceError: LocalizedError {
        case denied
        case noScreenshots
        case imageUnavailable
        case itemUnavailable
        case saveFailed(String)

        var errorDescription: String? {
            switch self {
            case .denied: return "Allow Photos access for Cod in iPhone Settings, or tap Photos & videos to choose one without granting library access."
            case .noScreenshots: return "No accessible screenshots found. Take a screenshot and let it save to Photos. With Limited Access, include that screenshot in your allowed photos."
            case .imageUnavailable: return "This screenshot couldn't be loaded. Open it in Photos, let it finish downloading, then try again."
            case .itemUnavailable: return "This item couldn't be loaded. Open it in Photos, let it finish downloading, then try again."
            case let .saveFailed(reason): return reason
            }
        }
    }

    // MARK: - Authorization

    @discardableResult
    static func requestAccess(for level: PHAccessLevel = .readWrite) async -> PHAuthorizationStatus {
        let current = PHPhotoLibrary.authorizationStatus(for: level)
        guard current == .notDetermined else { return current }
        return await PHPhotoLibrary.requestAuthorization(for: level)
    }

    static func isAuthorized(for level: PHAccessLevel = .readWrite) -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: level)
        return status == .authorized || status == .limited
    }

    // MARK: - Saving

    @discardableResult
    static func save(_ image: UIImage, toAlbumNamed albumName: String?) async throws -> SaveDestination {
        let status = await requestAccess(for: .addOnly)
        guard status == .authorized || status == .limited else { throw ServiceError.denied }

        let requestedAlbum = albumName?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let album: PHAssetCollection?
        // Limited and add-only access cannot fetch user albums. Saving to the
        // main library still works, so preserve the user's image and let the
        // caller explain the fallback instead of failing the entire action.
        if let requestedAlbum, !requestedAlbum.isEmpty,
           PHPhotoLibrary.authorizationStatus(for: .readWrite) == .authorized {
            album = try await findOrCreateAlbum(named: requestedAlbum)
        } else {
            album = nil
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetChangeRequest.creationRequestForAsset(from: image)
                if let album,
                   let placeholder = request.placeholderForCreatedAsset,
                   let albumRequest = PHAssetCollectionChangeRequest(for: album) {
                    albumRequest.addAssets([placeholder] as NSArray)
                }
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ServiceError.saveFailed(error?.localizedDescription ?? "Photos refused the write."))
                }
            }
        }

        if let album {
            return .album(album.localizedTitle ?? requestedAlbum ?? "Cod")
        }
        return .library
    }

    private static func findOrCreateAlbum(named name: String) async throws -> PHAssetCollection {
        if let existing = album(named: name) { return existing }

        var identifier: String?
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCollectionChangeRequest.creationRequestForAssetCollection(withTitle: name)
                identifier = request.placeholderForCreatedAssetCollection.localIdentifier
            } completionHandler: { success, error in
                if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ServiceError.saveFailed(error?.localizedDescription ?? "Couldn't create the album."))
                }
            }
        }

        if let identifier,
           let created = PHAssetCollection.fetchAssetCollections(
               withLocalIdentifiers: [identifier], options: nil
           ).firstObject {
            return created
        }
        guard let fallback = album(named: name) else {
            throw ServiceError.saveFailed("Couldn't open the \(name) album.")
        }
        return fallback
    }

    private static func album(named name: String) -> PHAssetCollection? {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(format: "localizedTitle = %@", name)
        return PHAssetCollection.fetchAssetCollections(
            with: .album, subtype: .albumRegular, options: options
        ).firstObject
    }

    // MARK: - Reading screenshots

    struct ScreenshotHit {
        var image: UIImage
        var localIdentifier: String
    }

    /// The most recent item in the system Screenshots album.
    static func latestScreenshot() async throws -> ScreenshotHit {
        let status = await requestAccess(for: .readWrite)
        guard status == .authorized || status == .limited else { throw ServiceError.denied }

        guard let asset = latestScreenshotAsset() else { throw ServiceError.noScreenshots }

        let image = try await requestImage(for: asset)
        return ScreenshotHit(
            image: image,
            localIdentifier: asset.localIdentifier
        )
    }

    /// The newest accessible screenshot, without loading its picture.
    static func latestScreenshotAsset() -> PHAsset? {
        let collections = PHAssetCollection.fetchAssetCollections(
            with: .smartAlbum, subtype: .smartAlbumScreenshots, options: nil
        )

        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 1

        var asset: PHAsset?
        if let screenshots = collections.firstObject {
            asset = PHAsset.fetchAssets(in: screenshots, options: options).firstObject
        }
        if asset == nil {
            // Limited-access libraries don't expose smart albums. Search only
            // the accessible assets that are actually screenshots; returning
            // the newest arbitrary photo can surface something unintended.
            options.predicate = NSPredicate(
                format: "(mediaSubtype & %d) != 0",
                PHAssetMediaSubtype.photoScreenshot.rawValue
            )
            asset = PHAsset.fetchAssets(with: .image, options: options).firstObject
        }
        return asset
    }

    // MARK: - Reading a chosen item

    /// The original bytes of a photo, so an animated GIF keeps its motion.
    static func imageData(for asset: PHAsset) async throws -> Data {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.version = .current
        return try await withCheckedThrowingContinuation { continuation in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: options) { data, _, _, _ in
                if let data { continuation.resume(returning: data) }
                else { continuation.resume(throwing: ServiceError.itemUnavailable) }
            }
        }
    }

    /// Copies a video from Photos into Cod's temporary folder, stopping at the
    /// same size limit as a picked video. The caller owns the copy.
    static func videoFile(for asset: PHAsset) async throws -> URL {
        let resources = PHAssetResource.assetResources(for: asset)
        // An edited video has its result stored beside the original.
        guard let resource = resources.first(where: { $0.type == .fullSizeVideo })
            ?? resources.first(where: { $0.type == .video }) else { throw ServiceError.itemUnavailable }
        let ext = (resource.originalFilename as NSString).pathExtension.lowercased()
        let url = try TemporaryMedia.directory(.imports)
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension(["mp4", "mov", "m4v"].contains(ext) ? ext : "mov")
        let copy = try VideoCopy(to: url)
        do {
            try await withTaskCancellationHandler {
                try await copy.run(resource)
            } onCancel: { copy.cancel() }
            try Task.checkCancellation()
            return url
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    /// One download, written as it arrives so a long video never sits in memory.
    private final class VideoCopy: @unchecked Sendable {
        private let lock = NSLock()
        private let file: FileHandle
        private var request: PHAssetResourceDataRequestID?
        private var written = 0
        private var failure: Error?
        private var isCancelled = false

        init(to url: URL) throws {
            guard FileManager.default.createFile(atPath: url.path, contents: nil) else { throw ServiceError.itemUnavailable }
            file = try FileHandle(forWritingTo: url)
        }

        func run(_ resource: PHAssetResource) async throws {
            defer { try? file.close() }
            let options = PHAssetResourceRequestOptions()
            options.isNetworkAccessAllowed = true
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let id = PHAssetResourceManager.default().requestData(for: resource, options: options) { [self] data in
                    append(data)
                } completionHandler: { [self] error in
                    lock.lock(); let failure = failure ?? (isCancelled ? CancellationError() : error); lock.unlock()
                    if let failure { continuation.resume(throwing: failure) } else { continuation.resume() }
                }
                lock.lock()
                request = id
                let stop = isCancelled || failure != nil
                lock.unlock()
                if stop { PHAssetResourceManager.default().cancelDataRequest(id) }
            }
        }

        func cancel() { stop(CancellationError()) }

        private func append(_ data: Data) {
            lock.lock()
            guard failure == nil, !isCancelled else { lock.unlock(); return }
            written += data.count
            let isTooLarge = written > VideoReference.maximumBytes
            lock.unlock()
            if isTooLarge { stop(VideoImportError.tooLarge); return }
            do { try file.write(contentsOf: data) } catch { stop(error) }
        }

        private func stop(_ error: Error) {
            lock.lock()
            if error is CancellationError { isCancelled = true } else if failure == nil { failure = error }
            let id = request
            lock.unlock()
            if let id { PHAssetResourceManager.default().cancelDataRequest(id) }
        }
    }

    static func requestImage(for asset: PHAsset) async throws -> UIImage {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = true
        options.deliveryMode = .highQualityFormat
        options.resizeMode = .none
        options.isSynchronous = false

        return try await withCheckedThrowingContinuation { continuation in
            var resumed = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: options
            ) { image, info in
                // Photos can call back twice (degraded, then full). Ignore the
                // degraded pass and only resume once.
                let isDegraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard !resumed, !isDegraded else { return }
                if let image {
                    resumed = true
                    continuation.resume(returning: image.normalizedUp())
                } else {
                    // A final nil result can have no error dictionary. Always
                    // finish it instead of leaving the UI waiting forever.
                    resumed = true
                    continuation.resume(throwing: ServiceError.imageUnavailable)
                }
            }
        }
    }
}
