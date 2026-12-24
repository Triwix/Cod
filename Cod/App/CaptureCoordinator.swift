import Combine
import Photos
import SwiftUI
import UniformTypeIdentifiers

/// Central brain: owns the capture that's currently on the crop surface, runs
/// the instant actions, and routes anything that needs its own UI.
@MainActor
final class CaptureCoordinator: ObservableObject {
    struct Pending: Identifiable, Equatable {
        let id = UUID()
        var image: UIImage
        var origin: Snap.Origin
        /// Set when floating this image needs Pro, such as a PDF page opened
        /// for cropping. Copying, saving and sharing it stay free.
        var requires: ProFeature?

        static func == (lhs: Pending, rhs: Pending) -> Bool { lhs.id == rhs.id }
    }

    struct Route: Identifiable {
        enum Kind {
            case share([Any])
            case barcodes([Recognizer.BarcodeHit])
            case translate(String)
            case annotate(UIImage)
            case tool(FloatingToolSession)
            case pdf(PDFReference)
            case video(VideoReference, autoFloat: Bool = false)
            /// A picture, before it floats whole or is cropped.
            case picture(UIImage, origin: Snap.Origin)
            /// A tool opened from its tile on the Float tab.
            case newTool(FloatingToolKind)
            case newText
            case safariGuide
            case readable(UIImage)
            case saved(SavedReference)
            /// A tool editor opened with prepared settings, such as a new image set.
            case editor(FloatingToolConfiguration)
            /// The web video screen, optionally opening a link.
            case web(URL?)
            /// The Text editor with text read from a document, a translation
            /// or a PDF; `teleprompter` opens it as a script.
            case text(String, teleprompter: Bool = false, note: String? = nil)
            /// Controls for what's floating and any timers still running.
            case nowFloating

            /// Setting up is over once the window is open, so the Float tab
            /// comes back with its bar. Videos stay: their speed and sound
            /// change while they float.
            var closesOnceFloating: Bool {
                switch self {
                case .newTool, .newText, .editor: return true
                default: return false
                }
            }
        }

        let id = UUID()
        var kind: Kind
    }

    @Published var pending: Pending?
    @Published var route: Route?
    @Published var toast: Toast?
    @Published var isWorking = false
    /// Invalidates asynchronous document loads when another explicit input wins.
    @Published private(set) var explicitInputID = UUID()
    var isFloatListVisible = true
    @Published private(set) var sharedImages: [SharedImageInbox.Entry] = []
    @Published private(set) var sharedInboxError: String?
    private let sharedInbox: SharedImageInbox
    private let quickHandoff: QuickFloatHandoff
    private let linkHandoff: SharedLinkHandoff
    /// A shared link that didn't open by itself, waiting for a tap.
    @Published private(set) var waitingLink: SharedLinkHandoff.Link?
    /// What the image floating now needs, so restoring it keeps the rule.
    private var floatingRequirement: ProFeature?
    private var quickRequestID: UUID?
    @Published private(set) var quickSharePreview: QuickFloatHandoff.Payload?
    @Published private(set) var lastExternalImageSize: CGSize?
    /// True when Cod was opened purely to float something, so the UI can stay
    /// out of the way instead of flashing the whole app.
    @Published var floatOnlyLaunch = false
    /// The Pro screen, shown when a free user tries to float a Pro feature.
    @Published var proPrompt: ProPrompt?

    struct ProPrompt: Identifiable {
        let id = UUID()
        /// What was tapped; nil when opened from Settings.
        var feature: ProFeature?
    }

    let store: SnapStore
    let settings: AppSettings
    let pip: PiPPinController
    let pro: ProStore

    /// `CGRect` only gained `Hashable` conformance in iOS 18. The app targets
    /// iOS 17, and the actual crop is integral anyway, so key history entries
    /// by the pixel rectangle that was written rather than the fractional drag
    /// rectangle.
    /// History entries already written for the crop currently on screen, keyed
    /// by selection rect — so floating and then copying text from the same
    /// selection updates one entry instead of creating two.
    private var archivedCrops: [PixelRectKey: Snap.ID] = [:]
    private var pipStatusCancellable: AnyCancellable?
    private var isAwaitingFloatResult = false
    private var dismissSelectionOnFloatSuccess = false
    private var imagePreparationID: UUID?
    private var imagePreparationTask: Task<Void, Never>?

    init(
        store: SnapStore,
        settings: AppSettings,
        pip: PiPPinController,
        pro: ProStore? = nil,
        sharedInbox: SharedImageInbox = .shared,
        quickHandoff: QuickFloatHandoff = .shared,
        linkHandoff: SharedLinkHandoff = .shared
    ) {
        self.store = store
        self.settings = settings
        self.pip = pip
        self.pro = pro ?? .shared
        self.sharedInbox = sharedInbox
        self.quickHandoff = quickHandoff
        self.linkHandoff = linkHandoff
        observePiPStatus()
    }

    convenience init() {
        self.init(
            store: .shared,
            settings: .shared,
            pip: .shared
        )
    }

    // MARK: - Pro

    /// True when Pro is active. Otherwise opens the Pro screen for this
    /// feature and ends any one-tap launch so the app is visible.
    func unlocks(_ feature: ProFeature) -> Bool {
        if pro.isPro { return true }
        floatOnlyLaunch = false
        finishQuickRequest(success: false)
        proPrompt = .init(feature: feature)
        return false
    }

    // MARK: - Web video

    /// Opens the web video screen. Floating web video is part of Videos & GIFs
    /// in Pro; Safari's own extension stays free.
    func openWebVideo(_ url: URL? = nil) {
        prioritizeExplicitInput()
        guard unlocks(.video) else { return }
        dismissSelection()
        floatOnlyLaunch = false
        route = .init(kind: .web(url))
    }

    /// Opens a link shared to Cod's Share extension in the last few minutes,
    /// unless a newer image is waiting to float. The link then waits for a tap.
    func receiveSharedLink(now: Date = Date()) -> Bool {
        guard let link = linkHandoff.pending(now: now) else {
            refreshWaitingLink(now: now)
            return false
        }
        if let imageDate = quickHandoff.automaticStartDate(now: now), imageDate > link.createdAt {
            linkHandoff.deferOpening(link.id)
            refreshWaitingLink(now: now)
            return false
        }
        openSharedLink(link)
        return true
    }

    /// The link is only used up once its page can open. On the free tier it
    /// waits on the Float tab, so subscribing doesn't lose it.
    func openSharedLink(_ link: SharedLinkHandoff.Link) {
        if pro.isPro { linkHandoff.remove(link.id) } else { linkHandoff.deferOpening(link.id) }
        openWebVideo(link.url)
        refreshWaitingLink()
    }

    func discardWaitingLink() {
        if let waitingLink { linkHandoff.remove(waitingLink.id) }
        refreshWaitingLink()
    }

    func refreshWaitingLink(now: Date = Date()) {
        let link = linkHandoff.waiting(now: now)
        if link != waitingLink { waitingLink = link }
    }

    // MARK: - Ingestion

    func openReadableImage(_ image: UIImage) {
        prioritizeExplicitInput(); dismissSelection()
        floatOnlyLaunch = false
        route = .init(kind: .readable(image))
    }

    func floatSavedReference(_ id: UUID) {
        prioritizeExplicitInput()
        let request = explicitInputID
        do {
            if let item = SavedReferenceStore.shared.items.first(where: { $0.id == id }) {
                // Saved cards and tool presets are Pro; starred images stay free.
                guard unlocks(.savedCards) else { return }
                if let card = item.text {
                    let image = try FloatingText.render(card.text, fontSize: card.fontSize, palette: card.palette,
                        colors: card.colors ?? card.palette.colors(for: currentInterfaceStyle))
                    receiveFloatIntentImage(image)
                } else if var tool = item.tool {
                    tool.interfaceStyle = currentInterfaceStyle
                    if tool.hasTimerAlarm {
                        Task {
                            do {
                                try await FloatingTimerAlarms.shared.authorize()
                                guard request == explicitInputID else { return }
                                floatTool(.init(configuration: tool), feature: .savedCards)
                            } catch { if request == explicitInputID { toast = .failure("Couldn't start alarm preset", error.localizedDescription) } }
                        }
                    } else { floatTool(.init(configuration: tool), feature: .savedCards) }
                } else { throw SavedReferenceError.invalidContent }
                return
            }
            if let snap = store.snaps.first(where: { $0.id == id && $0.isFavorite }) {
                if snap.isVideo { reopenVideo(snap, float: true) }
                else if let image = store.image(for: snap) {
                    if let feature = snap.requiredFeature, !unlocks(feature) { return }
                    receiveFloatIntentImage(image, requires: snap.requiredFeature)
                }
                else { throw SavedReferenceError.missing }
                return
            }
            throw SavedReferenceError.missing
        } catch { toast = .failure("Couldn't open reference", error.localizedDescription) }
    }

    var currentInterfaceStyle: UIUserInterfaceStyle {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        // OpenIntent can arrive while Control Center is still dismissing and
        // our scene is inactive. Its own key window already has valid traits.
        let preferred = scenes.first(where: { $0.activationState == .foregroundActive })
        let window = preferred?.windows.first(where: \.isKeyWindow)
            ?? scenes.flatMap(\.windows).first(where: \.isKeyWindow)
        return window?.traitCollection.userInterfaceStyle ?? .light
    }

    func receiveExternalImage(_ image: UIImage, origin: Snap.Origin = .shared) {
        lastExternalImageSize = image.pixelSize
        finishQuickRequest(success: false)
        try? quickHandoff.deferAutomaticStart()
        if settings.oneTapFloat {
            CodDiagnosticLog.record("direct image received; automatic float \(Int(image.pixelSize.width))x\(Int(image.pixelSize.height))")
            floatImmediately(image: image, origin: origin, minimalUI: true, reusePreparedPlayback: false)
        } else {
            restoreFloatingSelection(image, origin: origin)
        }
    }

    /// Explicit Float actions never consult the crop preference or substitute
    /// the latest library photo. Record actual receipt for native handoff QA.
    func receiveFloatIntentImage(_ image: UIImage, requires: ProFeature? = nil) {
        prioritizeExplicitInput()
        lastExternalImageSize = image.pixelSize
        CodDiagnosticLog.record("float intent received \(Int(image.pixelSize.width))x\(Int(image.pixelSize.height))")
        floatImmediately(image: image, minimalUI: true, reusePreparedPlayback: false, requires: requires)
    }

    @discardableResult
    func receiveQuickShare(retry: Bool = false, expectedID: UUID? = nil, fromNotification: Bool = false) -> Bool {
        guard !isWorking, !pip.status.isBusy else { return false }
        guard pending == nil || expectedID != nil else { return false }
        do {
            let payload: QuickFloatHandoff.Payload?
            if fromNotification, let id = expectedID { payload = try quickHandoff.claimNotification(id) }
            else { payload = try (retry ? quickHandoff.retry() : quickHandoff.claim(expectedID: expectedID)) }
            refreshQuickSharePreview()
            guard let payload else {
                if fromNotification {
                    toast = .failure("This notification is no longer current", "The image was already handled or replaced by a newer share. No other image was floated.")
                }
                return true
            }
            finishQuickRequest(success: false)
            lastExternalImageSize = payload.image.pixelSize
            quickRequestID = payload.id
            // Shared text arrives as a rendered card, which is a Pro feature
            // in either mode (cropping it would float it as an image).
            if payload.isText, !unlocks(.textCards) { return true }
            CodDiagnosticLog.record("quick share claimed id=\(payload.id) elapsed=\(Int(Date().timeIntervalSince(payload.createdAt) * 1_000))ms")
            if payload.mode == .float {
                floatImmediately(image: payload.image, minimalUI: true, reusePreparedPlayback: false)
            } else {
                restoreFloatingSelection(payload.image)
            }
        } catch {
            toast = .failure("Couldn't receive shared image", error.localizedDescription)
        }
        return true
    }

    func refreshQuickSharePreview() {
        do { quickSharePreview = try quickHandoff.preview() }
        catch { quickSharePreview = nil }
    }

    func prioritizeExplicitInput() {
        supersedeRequests()
        finishQuickRequest(success: false)
        try? quickHandoff.deferAutomaticStart()
        linkHandoff.deferPending()
    }

    /// Anything still loading for an earlier request is dropped when it
    /// finishes. Work that suspends compares `explicitInputID` afterwards.
    private func supersedeRequests() {
        cancelImagePreparation()
        explicitInputID = UUID()
    }

    /// Ends a loading state without hiding a newer request's progress.
    private func finishWork() { isWorking = isAwaitingFloatResult || imagePreparationID != nil }

    func discardQuickShare() {
        do {
            try quickHandoff.discard()
            quickRequestID = nil
            quickSharePreview = nil
        } catch { toast = .failure("Couldn't remove shared image", error.localizedDescription) }
    }

    private func finishQuickRequest(success: Bool) {
        guard let id = quickRequestID else { return }
        quickRequestID = nil
        do { try quickHandoff.finish(id, success: success) }
        catch { CodDiagnosticLog.record("quick share acknowledgement failed: \(error.localizedDescription)") }
        refreshQuickSharePreview()
    }

    func refreshSharedImages() {
        do {
            sharedImages = try sharedInbox.entries()
            sharedInboxError = nil
        } catch {
            sharedInboxError = error.localizedDescription
        }
    }

    func openSharedImage(_ entry: SharedImageInbox.Entry, float: Bool) {
        do {
            let image = try sharedInbox.image(for: entry.id)
            // Explicit user choice takes priority over arrival-mode settings.
            // Keep the durable inbox original for retries and future crops.
            if float { floatImmediately(image: image, minimalUI: true) }
            else { restoreFloatingSelection(image) }
        } catch {
            toast = .failure("Couldn't open shared image", error.localizedDescription)
        }
    }

    func removeSharedImage(_ entry: SharedImageInbox.Entry) {
        do {
            try sharedInbox.remove(entry.id)
            refreshSharedImages()
        } catch {
            toast = .failure("Couldn't remove shared image", error.localizedDescription)
        }
    }

    func present(image: UIImage, origin: Snap.Origin) {
        prepareImage(image) { [weak self] normalized in
            self?.presentPreparedImage(normalized, origin: origin)
        }
    }

    private func presentPreparedImage(_ normalized: UIImage, origin: Snap.Origin) {
        archivedCrops.removeAll()
        Haptics.prepare()

        switch settings.arrivalMode {
        case .selection:
            withAnimation(.easeOut(duration: 0.22)) {
                pending = Pending(image: normalized, origin: origin)
            }
            // AVKit takes seconds to make PiP available the first time. Start
            // that clock now, while the user is choosing a region, so tapping
            // Float feels immediate rather than looking like a hang.
            if settings.enabledActions.contains(.float) { pip.prewarm() }
        case .instant:
            let rect = CGRect(origin: .zero, size: normalized.pixelSize)
            run(settings.instantAction, image: normalized, rect: rect, origin: origin, dismiss: false)
        case .library:
            if settings.historyLimit == .off {
                // Arrival mode and history can be configured independently.
                // Falling back to selection avoids claiming an image was filed
                // when the store immediately discards it.
                pending = Pending(image: normalized, origin: origin)
                toast = .info("History is off", "Select a region instead, or enable History in Settings.")
                if settings.enabledActions.contains(.float) { pip.prewarm() }
            } else {
                let snap = store.add(image: normalized, origin: origin)
                toast = store.snaps.contains(where: { $0.id == snap.id })
                    ? .success("Added to Recents")
                    : .failure("Couldn't add to Recents", store.storageIssue)
            }
        }
    }

    /// Straight to the floating window — no crop surface, no action bar.
    /// This is the path the Shortcuts/share-sheet entries use.
    func floatImmediately(
        image: UIImage,
        origin: Snap.Origin = .shared,
        minimalUI: Bool = false,
        reusePreparedPlayback: Bool = true,
        recordsHistory: Bool = true,
        requires: ProFeature? = nil
    ) {
        supersedeRequests()
        prepareImage(image) { [weak self] normalized in
            self?.floatPreparedImage(normalized, origin: origin, minimalUI: minimalUI,
                                     reusePreparedPlayback: reusePreparedPlayback,
                                     recordsHistory: recordsHistory, requires: requires)
        }
    }

    private func floatPreparedImage(_ normalized: UIImage, origin: Snap.Origin,
                                    minimalUI: Bool, reusePreparedPlayback: Bool,
                                    recordsHistory: Bool, requires: ProFeature?) {
        pending = nil
        archivedCrops.removeAll()
        if minimalUI { floatOnlyLaunch = true }
        startFloating(
            normalized,
            dismissSelectionOnSuccess: false,
            reusePreparedPlayback: reusePreparedPlayback,
            requires: requires
        )

        if recordsHistory, pip.status != .unsupported {
            archive(normalized, rect: CGRect(origin: .zero, size: normalized.pixelSize), origin: origin,
                    requires: requires)
        }
    }

    private func prepareImage(_ image: UIImage, then action: @escaping @MainActor (UIImage) -> Void) {
        cancelImagePreparation()
        // Already decoded imports keep their synchronous request bookkeeping;
        // only an actual redraw leaves the main actor.
        guard image.imageOrientation != .up || image.scale != 1 else { action(image); return }
        let id = UUID()
        imagePreparationID = id
        isWorking = true
        imagePreparationTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled else { return }
            let normalized = await Task.detached(priority: .userInitiated) { image.normalizedUp() }.value
            guard let self, !Task.isCancelled, self.imagePreparationID == id else { return }
            self.imagePreparationID = nil
            self.imagePreparationTask = nil
            self.isWorking = self.isAwaitingFloatResult
            action(normalized)
        }
    }

    private func cancelImagePreparation() {
        guard imagePreparationID != nil else { return }
        imagePreparationID = nil
        imagePreparationTask?.cancel()
        imagePreparationTask = nil
        if !isAwaitingFloatResult { isWorking = false }
    }

    /// Floats the newest screenshot whole, for Back Tap / Action Button.
    func floatLatestScreenshot(minimalUI: Bool = false) async {
        // Start AVKit warming while Photos is still fetching.
        pip.prewarm()
        if minimalUI { floatOnlyLaunch = true }
        supersedeRequests()
        let request = explicitInputID
        do {
            guard await waitForScreenshotSettle() else {
                if request == explicitInputID { floatOnlyLaunch = false }
                return
            }
            let hit = try await PhotoLibraryService.latestScreenshot()
            guard request == explicitInputID else { return }
            settings.lastSeenScreenshotID = hit.localIdentifier
            floatImmediately(image: hit.image, origin: .screenshot, minimalUI: minimalUI)
        } catch {
            guard request == explicitInputID else { return }
            floatOnlyLaunch = false
            toast = .failure("Couldn't load screenshot", error.localizedDescription)
        }
    }

    func dismissSelection() {
        cancelImagePreparation()
        finishQuickRequest(success: false)
        withAnimation(.easeOut(duration: 0.2)) { pending = nil }
    }

    /// Restore an image for explicit user action, regardless of the configured
    /// arrival mode. Instant Float must not reopen PiP in a restoration loop.
    func restoreFloatingSelection(_ image: UIImage, origin: Snap.Origin = .shared, requires: ProFeature? = nil) {
        supersedeRequests()
        // Hand over from a float that hasn't started yet: later status changes
        // belong to it, so its loading state has to end here.
        let isReplacingFloat = isAwaitingFloatResult && pip.status == .preparing
        if isAwaitingFloatResult { finishFloatAttempt() }
        if isReplacingFloat { pip.stop() }
        floatOnlyLaunch = false
        archivedCrops.removeAll()
        pending = Pending(image: image, origin: origin, requires: requires)
    }

    /// Returning from Picture in Picture keeps what the image needed to float.
    func restoreFromPictureInPicture(_ image: UIImage) {
        restoreFloatingSelection(image, requires: floatingRequirement)
    }

    /// Opens the newest screenshot, to float it whole or crop it.
    func openLatestScreenshot() async {
        prioritizeExplicitInput()
        let request = explicitInputID
        do {
            guard await waitForScreenshotSettle() else { return }
            let hit = try await PhotoLibraryService.latestScreenshot()
            guard request == explicitInputID else { return }
            settings.lastSeenScreenshotID = hit.localIdentifier
            openPicture(hit.image, origin: .screenshot)
        } catch {
            guard request == explicitInputID else { return }
            toast = .failure("Couldn't load screenshot", error.localizedDescription)
        }
    }

    func openPicture(_ image: UIImage, origin: Snap.Origin) {
        floatOnlyLaunch = false
        route = .init(kind: .picture(image, origin: origin))
    }

    /// Pulls the newest item from the Screenshots album onto the crop surface.
    func captureLatestScreenshot(force: Bool = true) async {
        // An automatic check gives way to anything asked for meanwhile.
        if force { supersedeRequests() }
        let request = explicitInputID
        do {
            // Give Photos time to commit a screenshot before asking which asset
            // is newest. Waiting after the fetch only delays an already-stale
            // result and defeats the setting's purpose.
            guard await waitForScreenshotSettle() else { return }
            let hit = try await PhotoLibraryService.latestScreenshot()
            guard request == explicitInputID, force || (pending == nil && route == nil) else { return }
            if !force, hit.localIdentifier == settings.lastSeenScreenshotID { return }
            settings.lastSeenScreenshotID = hit.localIdentifier
            if force { restoreFloatingSelection(hit.image, origin: .screenshot) }
            else { present(image: hit.image, origin: .screenshot) }
        } catch {
            // Checking on its own when Cod opens isn't a request. Only report
            // a failure the person asked for.
            guard force, request == explicitInputID else { return }
            toast = .failure("Couldn't load screenshot", error.localizedDescription)
        }
    }

    /// Returns false when the enclosing capture task was cancelled while
    /// waiting, so a stale intent cannot surface an image later.
    private func waitForScreenshotSettle() async -> Bool {
        guard settings.captureDelay > 0 else { return !Task.isCancelled }
        do {
            try await Task.sleep(
                nanoseconds: UInt64(settings.captureDelay * 1_000_000_000)
            )
            return !Task.isCancelled
        } catch {
            return false
        }
    }

    func pasteFromClipboard() {
        if let data = UIPasteboard.general.data(forPasteboardType: UTType.gif.identifier), AnimatedImageImport.isAnimatedGIF(data) {
            prioritizeExplicitInput(); isWorking = true
            let request = explicitInputID
            Task {
                defer { finishWork() }
                do {
                    let video = try await AnimatedImageImport.video(data)
                    guard request == explicitInputID else { return }
                    route = .init(kind: .video(video))
                } catch { if request == explicitInputID { toast = .failure("Couldn't open animation", error.localizedDescription) } }
            }
            return
        }
        guard let image = UIPasteboard.general.image else {
            toast = .failure("Clipboard has no image")
            Haptics.warning()
            return
        }
        receiveExternalImage(image, origin: .pasted)
    }

    func reopen(_ snap: Snap) {
        supersedeRequests()
        if snap.isVideo { reopenVideo(snap); return }
        guard let image = store.image(for: snap) else {
            toast = .failure("That capture is missing its image")
            return
        }
        archivedCrops.removeAll()
        withAnimation(.easeOut(duration: 0.22)) {
            pending = Pending(image: image, origin: snap.origin, requires: snap.requiredFeature)
        }
    }

    // MARK: - Running actions

    func run(
        _ action: SnapAction,
        image: UIImage,
        rect: CGRect,
        origin: Snap.Origin = .unknown,
        dismiss: Bool = true,
        requires: ProFeature? = nil
    ) {
        // Floating keeps the crop surface only until the
        // system window confirms success, so a failed attempt is still usable.
        let keepSurface = action == .float
        if dismiss && !keepSurface { dismissSelection() }

        Task { await perform(action, image: image, rect: rect, origin: origin, requires: requires) }
    }

    private func perform(_ action: SnapAction, image: UIImage, rect: CGRect?, origin: Snap.Origin,
                         requires: ProFeature?) async {
        switch action {
        case .copyImage:
            UIPasteboard.general.image = image
            archive(image, rect: rect, origin: origin, requires: requires)
            toast = .success("Image copied")
            Haptics.success()

        case .copyText:
            await copyText(from: image, rect: rect, origin: origin, requires: requires)

        case .save:
            await save(image, rect: rect, origin: origin, requires: requires)

        case .share:
            archive(image, rect: rect, origin: origin, requires: requires)
            route = Route(kind: .share([image]))

        case .float:
            // The crop stays open behind the Pro screen, ready to float after.
            if let requires, !unlocks(requires) { return }
            supersedeRequests()
            archive(image, rect: rect, origin: origin, requires: requires)
            startFloating(image, dismissSelectionOnSuccess: true, requires: requires)

        case .qr:
            await scanCodes(in: image, rect: rect, origin: origin, requires: requires)

        case .translate:
            await translate(image, rect: rect, origin: origin, requires: requires)

        case .annotate:
            archive(image, rect: rect, origin: origin, requires: requires)
            route = Route(kind: .annotate(image))

        case .upload, .pin:
            // Decode retired preferences without exposing or running them.
            break
        }
    }

    // MARK: - Individual actions

    private func copyText(from image: UIImage, rect: CGRect?, origin: Snap.Origin, requires: ProFeature?) async {
        isWorking = true
        defer { finishWork() }
        do {
            let result = try await Recognizer.recognizeText(in: image)
            guard !result.isEmpty else {
                toast = .failure("No text found", "Try a tighter crop, or switch OCR to Accurate.")
                Haptics.warning()
                return
            }
            UIPasteboard.general.string = result.text
            archive(image, rect: rect, origin: origin, text: result.text, requires: requires)
            let preview = result.text.replacingOccurrences(of: "\n", with: " ")
            toast = .success("Text copied", String(preview.prefix(60)))
            Haptics.success()
        } catch {
            toast = .failure("OCR failed", error.localizedDescription)
        }
    }

    private func save(_ image: UIImage, rect: CGRect?, origin: Snap.Origin, requires: ProFeature?) async {
        isWorking = true
        defer { finishWork() }
        do {
            let requestedAlbum = settings.saveToDedicatedAlbum ? settings.albumName : nil
            let destination = try await PhotoLibraryService.save(image, toAlbumNamed: requestedAlbum)
            archive(image, rect: rect, origin: origin, requires: requires)
            switch destination {
            case let .album(name):
                toast = .success("Saved to Photos", "Album: \(name)")
            case .library where requestedAlbum?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false:
                toast = .success("Saved to Photos", "Dedicated albums need Full Photos Access; saved to Recents instead.")
            case .library:
                toast = .success("Saved to Photos")
            }
            Haptics.success()
        } catch {
            toast = .failure("Couldn't save", error.localizedDescription)
            Haptics.warning()
        }
    }

    private func scanCodes(in image: UIImage, rect: CGRect?, origin: Snap.Origin, requires: ProFeature?) async {
        isWorking = true
        defer { finishWork() }
        do {
            let hits = try await Recognizer.detectBarcodes(in: image)
            guard !hits.isEmpty else {
                toast = .failure("No codes found", "Make sure the whole code is inside the crop.")
                Haptics.warning()
                return
            }
            archive(image, rect: rect, origin: origin, barcodes: hits.map(\.payload), requires: requires)
            route = Route(kind: .barcodes(hits))
            Haptics.success()
        } catch {
            toast = .failure("Scan failed", error.localizedDescription)
        }
    }

    private func translate(_ image: UIImage, rect: CGRect?, origin: Snap.Origin, requires: ProFeature?) async {
        isWorking = true
        defer { finishWork() }
        do {
            let result = try await Recognizer.recognizeText(in: image)
            guard !result.isEmpty else {
                toast = .failure("No text to translate")
                Haptics.warning()
                return
            }
            archive(image, rect: rect, origin: origin, text: result.text, requires: requires)
            route = Route(kind: .translate(result.text))
        } catch {
            toast = .failure("OCR failed", error.localizedDescription)
        }
    }

    // MARK: - Floating

    private var archivedVideoIDs: Set<UUID> = []

    func floatVideo(_ reference: VideoReference, sound: Bool = false, repeats: Bool = FloatingVideoPlayback.defaultRepeats,
                    options: FloatingVideoOptions = .init()) {
        prioritizeExplicitInput()
        guard unlocks(.video) else { return }
        pip.stop()
        pending = nil
        floatOnlyLaunch = false
        isAwaitingFloatResult = true
        dismissSelectionOnFloatSuccess = false
        isWorking = true
        pip.float(video: reference, sound: sound, repeats: repeats, options: options)
        reference.savedOptions = options
        if let snapID = reference.snapID {
            store.setVideoOptions(options, for: snapID)
        } else if settings.historyLimit != .off, !archivedVideoIDs.contains(reference.id) {
            archivedVideoIDs.insert(reference.id)
            Task {
                do {
                    guard let snap = try await store.add(video: reference, limit: settings.historyLimit) else { return }
                    reference.snapID = snap.id
                    store.setVideoOptions(reference.savedOptions, for: snap.id)
                }
                catch {
                    archivedVideoIDs.remove(reference.id)
                    // Recents was cleared while the copy was being made.
                    guard !(error is CancellationError) else { return }
                    toast = .failure("Video wasn't saved in Recents", error.localizedDescription)
                }
            }
        }
    }

    /// Remembers a speed chosen while a video floats, so replaying it from
    /// Recents matches. The section only changes the next time it floats.
    func videoSpeedDidChange(_ speed: Float, for reference: VideoReference) {
        guard pip.videoReference?.id == reference.id else { return }
        pip.setVideoSpeed(speed, for: reference.id)
        reference.savedOptions.speed = speed
        // A first save still in progress reads savedOptions when it finishes.
        if let snapID = reference.snapID { store.setVideoOptions(reference.savedOptions, for: snapID) }
    }

    func reopenVideo(_ snap: Snap, float: Bool = false) {
        guard let url = store.videoURL(for: snap) else { return }
        prioritizeExplicitInput()
        let request = explicitInputID
        Task {
            do {
                let video = try await VideoReference.copy(from: url)
                video.snapID = snap.id
                video.savedOptions = snap.videoOptions
                guard request == explicitInputID else { return }
                // Replaying a saved video must not create a duplicate history item.
                archivedVideoIDs.insert(video.id)
                route = .init(kind: .video(video, autoFloat: float))
            } catch { if request == explicitInputID { toast = .failure("Couldn't open video", error.localizedDescription) } }
        }
    }

    /// `feature` names what the Pro screen leads with when it differs from
    /// the tool's own kind, such as PDF pages floated as an image set.
    func floatTool(_ session: FloatingToolSession, feature: ProFeature? = nil) {
        do { try session.configuration.validate() }
        catch { toast = .failure("Couldn't start tool", error.localizedDescription); return }
        if let needed = feature ?? .forTool(session.configuration.kind), !unlocks(needed) { return }
        prioritizeExplicitInput()
        // Stop the previous source before registering the new attempt: its
        // idle notification must not finish this request by mistake.
        pip.stop()
        pending = nil
        floatOnlyLaunch = false
        isAwaitingFloatResult = true
        dismissSelectionOnFloatSuccess = false
        isWorking = true
        pip.float(tool: session)
        if let document = session.document {
            recordDocument(document, configuration: session.configuration)
        } else {
            RecentFloats.shared.record(session.configuration)
        }
    }

    /// Floats an image or video from Recents again and moves it to the top,
    /// without saving a second copy.
    func floatSnap(_ snap: Snap) {
        if snap.isVideo {
            guard unlocks(.video) else { return }
            reopenVideo(snap, float: true)
        } else if let image = store.image(for: snap) {
            if let feature = snap.requiredFeature, !unlocks(feature) { return }
            floatImmediately(image: image, origin: snap.origin, minimalUI: true,
                             reusePreparedPlayback: false, recordsHistory: false, requires: snap.requiredFeature)
        } else { return }
        store.touch(snap.id)
    }

    /// Stores an auto-scroll document's rendered pages so Recents can float
    /// it again, off the main thread.
    private func recordDocument(_ document: ScrollingReference, configuration: FloatingToolConfiguration) {
        // Floated again from Recents: its pages are already stored.
        guard configuration.documentPages.isEmpty else {
            RecentFloats.shared.record(configuration)
            return
        }
        let pages = document.pages
        let name = document.name
        let clearCount = recents.clearCount
        documentSave = Task {
            guard let staged = try? await Task.detached(priority: .utility, operation: {
                try Slideshow.stagePages(pages)
            }).value else { return }
            // Recents was cleared while the pages were being written.
            guard clearCount == recents.clearCount else { staged.discard(); return }
            guard let names = try? staged.publish() else { return }
            var stored = configuration
            stored.text = name
            stored.documentPages = names
            recents.record(stored)
        }
    }
    private(set) var documentSave: Task<Void, Never>?
    private var recents: RecentFloats { .shared }

    /// Rebuilds a stored auto-scroll document for floating again.
    static func document(for configuration: FloatingToolConfiguration) -> ScrollingReference? {
        let pages = configuration.documentPages.compactMap(Slideshow.page(named:))
        guard !pages.isEmpty, pages.count == configuration.documentPages.count else { return nil }
        return try? ScrollingReference(images: pages, name: configuration.text)
    }

    /// Recents float straight away. Alarm timers still ask for permission first.
    func floatRecent(_ configuration: FloatingToolConfiguration) {
        var config = configuration
        config.interfaceStyle = currentInterfaceStyle
        prioritizeExplicitInput()
        let request = explicitInputID
        if config.kind == .document {
            guard let document = Self.document(for: config) else {
                toast = .failure("Couldn't float this document", "Its pages are no longer stored. Open the file again.")
                return
            }
            config.duration = document.duration(speed: config.scrollSpeed)
            floatTool(.init(configuration: config, document: document))
            return
        }
        if config.hasTimerAlarm {
            Task {
                do {
                    try await FloatingTimerAlarms.shared.authorize()
                    guard request == explicitInputID else { return }
                    floatTool(.init(configuration: config))
                } catch { if request == explicitInputID { toast = .failure("Couldn't start alarm timer", error.localizedDescription) } }
            }
        } else { floatTool(.init(configuration: config)) }
    }

    /// Opens the Image Set editor for pictures that are already prepared.
    func openImageSet(_ slides: Slideshow.Staged) {
        do {
            var config = FloatingToolConfiguration(kind: .slideshow)
            config.slideRatio = Slideshow.bestRatio(slides.ratios)
            config.slideNames = try slides.publish()
            // Starts with whole pictures; another shape crops them.
            if config.slideRatio != nil { config.windowShape = .original }
            prioritizeExplicitInput()
            floatOnlyLaunch = false
            route = .init(kind: .editor(config))
        } catch { toast = .failure("Couldn't create image set", error.localizedDescription) }
    }

    private func observePiPStatus() {
        pipStatusCancellable = pip.$status
            .sink { @MainActor [weak self] status in
                self?.handlePiPStatus(status)
            }
    }

    private func startFloating(
        _ image: UIImage,
        dismissSelectionOnSuccess: Bool,
        reusePreparedPlayback: Bool = true,
        requires: ProFeature? = nil
    ) {
        floatingRequirement = requires
        isAwaitingFloatResult = true
        self.dismissSelectionOnFloatSuccess = dismissSelectionOnSuccess
        isWorking = true
        toast = .info("Opening floating window…")
        pip.float(image, reusePreparedPlayback: reusePreparedPlayback)
    }

    private func handlePiPStatus(_ status: PiPPinController.Status) {
        guard isAwaitingFloatResult else { return }

        switch status {
        case .idle:
            finishQuickRequest(success: false)
            finishFloatAttempt()

        case .preparing:
            break

        case .active:
            let shouldDismiss = dismissSelectionOnFloatSuccess
            finishQuickRequest(success: true)
            finishFloatAttempt()
            if shouldDismiss { dismissSelection() }
            if route?.kind.closesOnceFloating == true { route = nil }
            let content = pip.videoReference != nil ? "video" : pip.toolSession == nil ? "image" : "tool"
            toast = .info("Floating", "Switch apps when you're ready. The \(content) stays in Picture in Picture.")

        case .unsupported:
            finishQuickRequest(success: false)
            finishFloatAttempt()
            floatOnlyLaunch = false
            toast = .failure(
                "Not available here",
                "Picture in Picture isn't available here. You can still crop, copy, save, and share images."
            )

        case let .failed(message):
            finishQuickRequest(success: false)
            finishFloatAttempt()
            floatOnlyLaunch = false
            toast = .failure("Couldn't start floating", message)
        }
    }

    private func finishFloatAttempt() {
        isAwaitingFloatResult = false
        dismissSelectionOnFloatSuccess = false
        isWorking = false
    }

    // MARK: - History

    /// Writes the crop to history, or enriches the entry already written for
    /// this same selection. A `nil` rect means "don't file this at all"
    /// (for actions on an already archived capture).
    private func archive(
        _ image: UIImage,
        rect: CGRect?,
        origin: Snap.Origin,
        text: String? = nil,
        barcodes: [String] = [],
        requires: ProFeature? = nil
    ) {
        guard settings.historyLimit != .off, let rect else { return }

        let key = PixelRectKey(rect)
        if let existingID = archivedCrops[key],
           var existing = store.snaps.first(where: { $0.id == existingID }) {
            if let text { existing.recognizedText = text }
            if !barcodes.isEmpty { existing.barcodes = barcodes }
            store.update(existing)
            return
        }

        let snap = store.add(image: image, origin: origin, recognizedText: text, barcodes: barcodes,
                             requiredFeature: requires)
        archivedCrops[key] = snap.id
    }
}
