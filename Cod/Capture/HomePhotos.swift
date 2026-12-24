import Photos
import SwiftUI

/// One of the person's own items, shown as a picture on the Float tab.
struct HomePhoto: Identifiable, Equatable {
    let asset: PHAsset
    var image: UIImage?

    var id: String { asset.localIdentifier }
    var isVideo: Bool { asset.mediaType == .video }
    var isAnimated: Bool { asset.playbackStyle == .imageAnimated }
    var durationText: String { FloatingToolConfiguration.time(asset.duration, roundingUp: true) }

    static func == (a: HomePhoto, b: HomePhoto) -> Bool {
        a.id == b.id && a.asset.modificationDate == b.asset.modificationDate && a.image === b.image
    }
}

/// The latest screenshot and newest photos and videos, as small previews.
/// Nothing is downloaded from iCloud or saved for a preview, and Photos leaves
/// hidden items out. Without Full Photos Access the Float tab shows examples.
@MainActor
final class HomePhotos: NSObject, ObservableObject {
    static let shared = HomePhotos()

    @Published private(set) var status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
    /// True while the person's own items are shown instead of examples.
    @Published private(set) var isShowingOwn = false
    @Published private(set) var screenshot: HomePhoto?
    /// The two newest photos and videos, newest first.
    @Published private(set) var recent: [HomePhoto] = []
    /// Tiny pictures of what comes after those, for the See all button.
    @Published private(set) var roll: [UIImage] = []
    private var rollIDs: [String] = []

    /// Limited access would show an old screenshot as the latest one.
    var hasFullAccess: Bool { status == .authorized }

    private struct Assets {
        var screenshot: PHAsset?
        var recent: [PHAsset]
        var roll: [PHAsset]
    }

    private var generation = UUID()
    private var requests: [PHImageRequestID] = []
    private var isObserving = false
    private var pendingChange: Task<Void, Never>?

    func refresh(enabled: Bool) {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current != status { status = current }
        generation = UUID()
        guard enabled, hasFullAccess else { clear(); return }
        // Registering before access is granted would ask for permission.
        if !isObserving {
            isObserving = true
            PHPhotoLibrary.shared().register(self)
        }
        let request = generation
        Task {
            let assets = await Task.detached(priority: .userInitiated) { Self.fetch() }.value
            guard request == generation else { return }
            show(assets, for: request)
        }
    }

    /// Asks once. After that only iPhone Settings can change the answer.
    func requestAccess(enabled: Bool) async {
        await PhotoLibraryService.requestAccess()
        refresh(enabled: enabled)
    }

    private func clear() {
        cancelRequests()
        if isShowingOwn { isShowingOwn = false }
        if screenshot != nil { screenshot = nil }
        if !recent.isEmpty { recent = [] }
        if !roll.isEmpty { roll = [] }
        rollIDs = []
    }

    private func cancelRequests() {
        requests.forEach(PHImageManager.default().cancelImageRequest)
        requests = []
    }

    nonisolated private static func fetch() -> Assets {
        let options = PHFetchOptions()
        options.predicate = NSPredicate(
            format: "mediaType == %d OR mediaType == %d", PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        // Screenshots have to be left out here: a subtype predicate also drops
        // ordinary PNG pictures. Results load as they are read.
        options.fetchLimit = 300
        let result = PHAsset.fetchAssets(with: options)
        // The latest screenshot has its own place.
        let recent = newest(2, of: result.count) { index in
            let asset = result.object(at: index)
            return asset.mediaSubtypes.contains(.photoScreenshot) ? nil : asset
        }
        let screenshot = PhotoLibraryService.latestScreenshotAsset()
        // See all looks like the library, so it has the other screenshots too.
        // A few extra, for items whose picture isn't on this iPhone.
        let shown = Set((recent + [screenshot].compactMap { $0 }).map(\.localIdentifier))
        let roll = newest(RollMosaic.most + 3, of: result.count) { index in
            let asset = result.object(at: index)
            return shown.contains(asset.localIdentifier) ? nil : asset
        }
        return Assets(screenshot: screenshot, recent: recent, roll: roll)
    }

    /// The first usable items, reading no more than it needs.
    nonisolated static func newest<Item>(_ limit: Int, of count: Int, item: (Int) -> Item?) -> [Item] {
        var found: [Item] = []
        for index in 0..<count where found.count < limit {
            if let next = item(index) { found.append(next) }
        }
        return found
    }

    private func show(_ assets: Assets, for request: UUID) {
        cancelRequests()
        // Keep a picture that is already on screen while its update loads.
        func photo(_ asset: PHAsset) -> HomePhoto {
            let known = [screenshot].compactMap { $0 } + recent
            return HomePhoto(asset: asset, image: known.first { $0.id == asset.localIdentifier }?.image)
        }
        screenshot = assets.screenshot.map(photo)
        recent = assets.recent.map(photo)
        isShowingOwn = true
        if let asset = assets.screenshot { load(asset, side: 400, for: request) }
        for (index, asset) in assets.recent.enumerated() { load(asset, side: index == 0 ? 700 : 400, for: request) }
        showRoll(assets.roll, for: request)
    }

    /// Reads the tiny pictures away from the main thread and shows them at once.
    private func showRoll(_ assets: [PHAsset], for request: UUID) {
        let ids = assets.map(\.localIdentifier)
        guard ids != rollIDs || roll.isEmpty else { return }
        Task {
            let pictures = await Task.detached(priority: .utility) { Self.thumbnails(of: assets) }.value
            guard request == generation else { return }
            rollIDs = ids
            roll = pictures
        }
    }

    nonisolated private static func thumbnails(of assets: [PHAsset]) -> [UIImage] {
        var found: [UIImage] = []
        for asset in assets where found.count < RollMosaic.most {
            // The ready-made thumbnail is quickest, but not every item has one.
            if let image = thumbnail(of: asset, .fastFormat) ?? thumbnail(of: asset, .highQualityFormat) { found.append(image) }
        }
        return found
    }

    nonisolated private static func thumbnail(of asset: PHAsset, _ mode: PHImageRequestOptionsDeliveryMode) -> UIImage? {
        let options = PHImageRequestOptions()
        options.isSynchronous = true
        options.isNetworkAccessAllowed = false
        options.deliveryMode = mode
        options.resizeMode = .fast
        var found: UIImage?
        PHImageManager.default().requestImage(
            for: asset, targetSize: CGSize(width: 120, height: 120), contentMode: .aspectFill, options: options
        ) { image, _ in found = image }
        return found
    }

    private func load(_ asset: PHAsset, side: CGFloat, for request: UUID) {
        let options = PHImageRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        let shortest = CGFloat(max(1, min(asset.pixelWidth, asset.pixelHeight)))
        let scale = min(1, side / shortest)
        let size = CGSize(width: CGFloat(asset.pixelWidth) * scale, height: CGFloat(asset.pixelHeight) * scale)
        let id = PHImageManager.default().requestImage(
            for: asset, targetSize: size, contentMode: .aspectFill, options: options
        ) { [weak self] image, _ in
            guard let image else { return }
            Task { @MainActor in
                guard let self, request == self.generation else { return }
                self.set(image, for: asset.localIdentifier)
            }
        }
        requests.append(id)
    }

    private func set(_ image: UIImage, for id: String) {
        // The small version can arrive after the sharp one.
        func isBetter(than old: UIImage?) -> Bool { (old?.size.width ?? 0) <= image.size.width }
        if screenshot?.id == id, isBetter(than: screenshot?.image) { screenshot?.image = image }
        if let index = recent.firstIndex(where: { $0.id == id }), isBetter(than: recent[index].image) { recent[index].image = image }
    }

    private func libraryDidChange() {
        guard isShowingOwn else { return }
        // Photos reports one new item as several changes.
        pendingChange?.cancel()
        pendingChange = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, isShowingOwn else { return }
            refresh(enabled: true)
        }
    }
}

extension HomePhotos: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in self.libraryDidChange() }
    }
}
