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
    /// The large picture: the newest video, or the newest photo without one.
    @Published private(set) var main: HomePhoto?
    @Published private(set) var others: [HomePhoto] = []

    /// Limited access would show an old screenshot as the latest one.
    var hasFullAccess: Bool { status == .authorized }

    private struct Assets {
        var screenshot: PHAsset?
        var main: PHAsset?
        var others: [PHAsset]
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
        if main != nil { main = nil }
        if !others.isEmpty { others = [] }
    }

    private func cancelRequests() {
        requests.forEach(PHImageManager.default().cancelImageRequest)
        requests = []
    }

    nonisolated private static func fetch() -> Assets {
        func newest(_ type: PHAssetMediaType, _ count: Int) -> [PHAsset] {
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            // Photos has to be filtered here: a subtype predicate also drops
            // ordinary PNG pictures. Results load as they are read.
            options.fetchLimit = type == .image ? 300 : count
            let result = PHAsset.fetchAssets(with: type, options: options)
            var found: [PHAsset] = []
            for index in 0..<result.count where found.count < count {
                let asset = result.object(at: index)
                // The latest screenshot has its own card.
                if !asset.mediaSubtypes.contains(.photoScreenshot) { found.append(asset) }
            }
            return found
        }
        let picked = arrange(photos: newest(.image, 3), videos: newest(.video, 3))
        return Assets(screenshot: PhotoLibraryService.latestScreenshotAsset(), main: picked.main, others: picked.others)
    }

    /// The newest video leads because it moves; the newest photos sit beside
    /// it. With too few photos, more videos fill in, and the other way round.
    nonisolated static func arrange<Item>(photos: [Item], videos: [Item]) -> (main: Item?, others: [Item]) {
        let ordered = Array(videos.prefix(1)) + photos + Array(videos.dropFirst())
        return (ordered.first, Array(ordered.dropFirst().prefix(2)))
    }

    private func show(_ assets: Assets, for request: UUID) {
        cancelRequests()
        // Keep a picture that is already on screen while its update loads.
        func photo(_ asset: PHAsset) -> HomePhoto {
            let known = [screenshot, main].compactMap { $0 } + others
            return HomePhoto(asset: asset, image: known.first { $0.id == asset.localIdentifier }?.image)
        }
        screenshot = assets.screenshot.map(photo)
        main = assets.main.map(photo)
        others = assets.others.map(photo)
        isShowingOwn = true
        for asset in [assets.screenshot, assets.main].compactMap({ $0 }) { load(asset, side: 700, for: request) }
        for asset in assets.others { load(asset, side: 300, for: request) }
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
        if main?.id == id, isBetter(than: main?.image) { main?.image = image }
        if let index = others.firstIndex(where: { $0.id == id }), isBetter(than: others[index].image) { others[index].image = image }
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
