import PhotosUI
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var coordinator: CaptureCoordinator
    @EnvironmentObject private var pip: PiPPinController
    @EnvironmentObject private var settings: AppSettings

    @EnvironmentObject private var pro: ProStore
    let showRecents: () -> Void
    /// Opens the guide over the whole app, as on the first launch.
    let showGuide: () -> Void

    /// One item opens by itself; several photos become an image set.
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var choosingMedia = false
    @State private var mixedSelection: MixedSelection?
    @State private var assetTask: Task<Void, Never>?
    /// Quick loads finish before a progress card would be worth showing.
    @State private var showsProgress = false
    @ObservedObject private var photos = HomePhotos.shared
    @StateObject private var recents = RecentFloats.shared
    @Environment(\.dynamicTypeSize) private var textSize
    @State private var imports = MediaImportState()
    @State private var selectedFile: URL?
    private var isLoadingPhoto: Bool { imports.isLoading }
    @State private var installingShortcut: FloatShortcut?
    @State private var importingFile = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var isOnScreen = false
    @State private var textDraft = ToolSetup.textDraft()
    @ScaledMetric(relativeTo: .subheadline) private var pictureHeight = 184.0

    private struct MixedSelection {
        var photos: [PhotosPickerItem]
        var first: PhotosPickerItem
        var videoCount: Int
    }

    /// Previews move only while the Float tab itself is what's being looked at.
    private var isLive: Bool {
        isOnScreen && scenePhase == .active && coordinator.route == nil && coordinator.pending == nil
    }
    private var playsClips: Bool {
        isLive && !reduceMotion && !isLowPower && !pip.isActive && !pip.status.isBusy
    }

    var body: some View {
        NavigationStack {
            List {
                Group { waitingCards }.listRowBackground(Color.codCard).listSectionSpacing(16)
                pictureSection
                if !recents.items.isEmpty {
                    Section {
                        RecentFloatsStrip(recents: recents).modifier(OpenRow(vertical: 6))
                    } header: {
                        HStack {
                            Text("Recents").modifier(SectionTitle())
                            Spacer()
                            Button("See all", action: showRecents)
                                .font(.subheadline).accessibilityLabel("See all recents")
                                .accessibilityIdentifier("see-all-recents")
                        }
                        .textCase(nil)
                        .listRowInsets(OpenRow.captionInsets)
                    }
                }
                toolSections
                if settings.hasCompletedIntroduction, !settings.hasDismissedFloatSetupTip {
                    Section { setupCard.listRowBackground(Color.codCard) } header: {
                        Text("Quick setup").modifier(SectionTitle()).padding(.bottom, 8).listRowInsets(OpenRow.captionInsets)
                    }
                }
            }
            // The rows already keep space around their pictures.
            .codFormStyle(spacing: 4)
            .floatingBar()
            .onAppear { coordinator.isFloatListVisible = true; isOnScreen = true; textDraft = ToolSetup.textDraft() }
            .onDisappear { coordinator.isFloatListVisible = false; isOnScreen = false }
            // Tools open over this screen, so it doesn't appear again.
            .onChange(of: coordinator.route?.id) { _, id in if id == nil { textDraft = ToolSetup.textDraft() } }
            .navigationTitle("Cod")
            // The name shares the bar with the buttons instead of taking a row
            // of its own. The system's inline title would sit in the middle.
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) }
                if #available(iOS 26, *) {
                    ToolbarItem(placement: .topBarLeading) { AppName() }.sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) { AppName() }
                }
                if !pro.isPro {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Pro") { coordinator.proPrompt = .init(feature: nil) }
                            .accessibilityLabel("Cod Pro").accessibilityIdentifier("home-pro")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: showGuide) { Image(systemName: "questionmark") }
                        .accessibilityLabel("Guide").accessibilityIdentifier("open-guide")
                }
            }
            .background(Color.codPage)
            .task { FloatingTimerAlarms.shared.monitor() }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: VisualFileImport.contentTypes) { result in
                do {
                    selectedFile = try result.get()
                } catch { imports.report(error) }
            }
        }
        .sheet(item: $installingShortcut) { shortcut in
            if let url = shortcut.fileURL { ShortcutInstaller(url: url) }
        }
        .task(id: pickerItems) { await loadSelection(pickerItems) }
        .task(id: selectedFile) { if let selectedFile { await openFile(selectedFile) } }
        .task(id: imports.requestID) {
            showsProgress = false
            guard imports.isLoading, (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
            showsProgress = imports.isLoading
        }
        .task(id: scenePhase) {
            // Also notices access changed in iPhone Settings.
            if scenePhase == .active { photos.refresh(enabled: settings.showsOwnPhotos) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange).receive(on: RunLoop.main)) { _ in
            isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
    }

    @ViewBuilder private var waitingCards: some View {
        if showsProgress || imports.failure != nil { Section { importFeedback } }
        if !settings.hasCompletedIntroduction { Section { introductionCard } }
        #if DEBUG
            if let size = coordinator.lastExternalImageSize {
                Text("Received image \(Int(size.width))x\(Int(size.height))")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("received-image-size")
            }
        #endif
        if coordinator.quickSharePreview != nil { Section { quickShare } }
        if let link = coordinator.waitingLink { Section { waitingLink(link) } }
        if !coordinator.sharedImages.isEmpty || coordinator.sharedInboxError != nil { Section { sharedImages } }
    }

    // MARK: - Pictures

    private var pictureSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                PictureRow(
                    photos: photos, height: min(pictureHeight, 260), playsClips: playsClips,
                    onOpen: { openAsset($0) },
                    onScreenshot: { Task { await coordinator.openLatestScreenshot() } },
                    onChoose: { choosingMedia = true })
                    .photosPicker(
                        isPresented: $choosingMedia, selection: $pickerItems,
                        maxSelectionCount: Slideshow.maximumImages, selectionBehavior: .ordered,
                        matching: .any(of: [.images, .videos]), preferredItemEncoding: .current, photoLibrary: .shared())
                    .disabled(coordinator.isWorking || isLoadingPhoto)
                if settings.showsOwnPhotos, !photos.hasFullAccess {
                    OwnPhotosRow(
                        canAsk: photos.status == .notDetermined,
                        onAllow: {
                            if photos.status == .notDetermined {
                                Task { await photos.requestAccess(enabled: settings.showsOwnPhotos) }
                            } else if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        },
                        onDismiss: { settings.showsOwnPhotos = false })
                        .padding(.top, 6)
                }
                sourceButtons
            }
            .modifier(OpenRow())
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                Text("Photos & videos").modifier(SectionTitle()).accessibilityAddTraits(.isHeader)
                Text("Tap a picture or tool to float it.")
                    .font(.subheadline).fontWeight(.regular).foregroundStyle(Color(.secondaryLabel)).textCase(nil)
            }
            .listRowInsets(OpenRow.captionInsets)
        }
        // An alert has no arrow, so it can't point at the wrong picture.
        .alert(
            "Videos float one at a time",
            isPresented: Binding(get: { mixedSelection != nil }, set: { if !$0 { mixedSelection = nil } }),
            presenting: mixedSelection
        ) { choice in
            if choice.photos.count > 1 {
                Button("Make a Set of \(choice.photos.count) Photos") { pickerItems = choice.photos }
            }
            Button("Open the First Item") { pickerItems = [choice.first] }
            Button("Cancel", role: .cancel) {}
        } message: { choice in
            Text(choice.photos.count > 1
                ? "An image set can hold only photos, so the \(choice.videoCount == 1 ? "video" : "videos") you chose can't join it."
                : "You can open the first item you chose, then come back for the next.")
        }
    }

    private var sourceButtons: some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
        return layout {
            sourceButton("Paste Image", icon: "doc.on.clipboard") { coordinator.pasteFromClipboard() }
                .accessibilityLabel("Paste Image from Clipboard")
            sourceButton("Choose File", icon: "folder") { importingFile = true }
                .accessibilityIdentifier("choose-file")
            sourceButton("Video from a Link", icon: "link") { coordinator.openWebVideo() }
                .accessibilityHint("Opens a YouTube or web video page in Cod, then floats its video")
                .accessibilityIdentifier("open-web-video")
        }
        // Equal heights when one title needs two lines.
        .fixedSize(horizontal: false, vertical: true)
        .disabled(coordinator.isWorking || isLoadingPhoto)
    }

    private func sourceButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.body.weight(.medium)).foregroundStyle(Color.accentColor).frame(minHeight: 22)
                Text(title).font(.footnote.weight(.medium)).foregroundStyle(.primary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 6).padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 72, maxHeight: .infinity)
            .background(Color.codCard, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PicturePressStyle())
    }

    /// Opens one of the pictures shown on this screen.
    private func openAsset(_ photo: HomePhoto) {
        assetTask?.cancel()
        let request = imports.begin()
        coordinator.prioritizeExplicitInput()
        let input = coordinator.explicitInputID
        let asset = photo.asset
        assetTask = Task {
            defer { imports.finish(request) }
            do {
                if photo.isVideo || photo.isAnimated {
                    let video: VideoReference
                    if photo.isVideo {
                        let file = try await PhotoLibraryService.videoFile(for: asset)
                        do { video = try await VideoReference.openOwned(file) }
                        catch { try? FileManager.default.removeItem(at: file); throw error }
                    } else {
                        video = try await AnimatedImageImport.video(try await PhotoLibraryService.imageData(for: asset))
                    }
                    try Task.checkCancellation()
                    guard imports.accepts(request), input == coordinator.explicitInputID else { return }
                    coordinator.route = .init(kind: .video(video))
                    return
                }
                let image = try await PhotoLibraryService.requestImage(for: asset)
                try Task.checkCancellation()
                guard imports.accepts(request), input == coordinator.explicitInputID else { return }
                coordinator.openPicture(image, origin: .imported)
            } catch { if !Task.isCancelled { imports.fail(error, for: request) } }
        }
    }

    /// One item opens by itself. Photos chosen together become an image set;
    /// a choice with videos in it asks, since those float alone.
    private func loadSelection(_ items: [PhotosPickerItem]) async {
        guard let first = items.first else { return }
        guard items.count > 1 else { await loadPhoto(first); return }
        let stills = items.filter { !Self.isMovie($0) }
        guard stills.count < items.count else { await loadImageSet(items); return }
        // The library sheet has to finish closing before a question can open.
        guard (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
        mixedSelection = MixedSelection(photos: stills, first: first, videoCount: items.count - stills.count)
        pickerItems = []
    }

    private static func isMovie(_ item: PhotosPickerItem) -> Bool {
        item.supportedContentTypes.contains { $0.conforms(to: .movie) }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        let request = imports.begin()
        coordinator.prioritizeExplicitInput()
        let input = coordinator.explicitInputID
        defer {
            if imports.accepts(request) {
                imports.finish(request)
                pickerItems = []
            }
        }
        do {
            if Self.isMovie(item) {
                guard let video = try await item.loadTransferable(type: PickedVideo.self) else {
                    throw VisualFileImport.ImportError.unavailable
                }
                try Task.checkCancellation()
                guard imports.accepts(request), input == coordinator.explicitInputID else { return }
                coordinator.route = .init(kind: .video(video.reference))
                return
            }
            guard let data = try await item.loadTransferable(type: Data.self) else {
                throw VisualFileImport.ImportError.unavailable
            }
            try Task.checkCancellation()
            guard imports.accepts(request), input == coordinator.explicitInputID else { return }
            if AnimatedImageImport.isAnimatedGIF(data) {
                let video = try await AnimatedImageImport.video(data)
                try Task.checkCancellation()
                guard imports.accepts(request), input == coordinator.explicitInputID else { return }
                coordinator.route = .init(kind: .video(video))
                return
            }
            let image = try await VisualFileImport.decodedImage(from: data)
            guard imports.accepts(request), input == coordinator.explicitInputID else { return }
            coordinator.openPicture(image, origin: .imported)
        } catch {
            if !Task.isCancelled { imports.fail(error, for: request) }
        }
    }

    /// Image sets need at least two pictures; one picture opens by itself.
    private func loadImageSet(_ items: [PhotosPickerItem]) async {
        guard items.count > 1 else { return }
        let request = imports.begin()
        coordinator.prioritizeExplicitInput()
        let input = coordinator.explicitInputID
        defer {
            if imports.accepts(request) { imports.finish(request); pickerItems = [] }
        }
        do {
            // Resized and written one at a time, so a large set never sits in
            // memory.
            let staged = try Slideshow.Staged()
            for item in items {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    throw VisualFileImport.ImportError.unavailable
                }
                try Task.checkCancellation()
                guard imports.accepts(request), input == coordinator.explicitInputID else { return }
                try await Slideshow.add(data, to: staged)
            }
            guard imports.accepts(request), input == coordinator.explicitInputID else { return }
            coordinator.openImageSet(staged)
        } catch { if !Task.isCancelled { imports.fail(error, for: request) } }
    }

    // MARK: - Tools

    @ViewBuilder private var toolSections: some View {
        Section {
            ToolGrid(columns: 3) {
                ForEach(FloatCategory.time.kinds) { kind in toolTile(kind) }
            }
            .modifier(OpenRow())
            .disabled(coordinator.isWorking)
        } header: {
            Text(FloatCategory.time.title).modifier(SectionTitle()).listRowInsets(OpenRow.captionInsets)
        }
        Section {
            ToolGrid(columns: 2) {
                ToolTile(
                    title: "Text & Teleprompter", name: "text", isPro: true,
                    isFloating: isFloating(.teleprompter),
                    onTap: { open(.newText, floating: .teleprompter) }
                ) { TextToolPreview(draft: textDraft).equatable() }
                toolTile(.system)
                toolTile(.speedometer)
                ToolTile(title: "Safari Video", name: "safari-video", onTap: { open(.safariGuide) }) {
                    PreviewPicture(image: UIImage(named: "ExampleKoi"), clip: .example, plays: playsClips)
                }
            }
            .modifier(OpenRow())
            .disabled(coordinator.isWorking)
        } header: {
            Text("Text, device & web").modifier(SectionTitle()).listRowInsets(OpenRow.captionInsets)
        }
    }

    private func toolTile(_ kind: FloatingToolKind) -> some View {
        let setup = ToolSetup.current(kind)
        return ToolTile(
            title: kind.title, name: kind.rawValue, isPro: ProFeature.forTool(kind) != nil, isFloating: isFloating(kind),
            onTap: { open(.newTool(kind), floating: kind) }
        ) { ToolPreview(setup: setup, isLive: isLive).equatable() }
    }

    private func isFloating(_ kind: FloatingToolKind) -> Bool {
        (pip.isActive || pip.status.isBusy) && pip.toolSession?.configuration.kind == kind
    }

    /// Slides a tool up over the Float tab, or the controls when it's floating.
    private func open(_ tool: CaptureCoordinator.Route.Kind, floating kind: FloatingToolKind? = nil) {
        coordinator.prioritizeExplicitInput()
        coordinator.route = .init(kind: kind.map(isFloating) == true ? .nowFloating : tool)
    }

    private func openFile(_ url: URL) async {
        let request = imports.begin()
        coordinator.prioritizeExplicitInput()
        let input = coordinator.explicitInputID
        defer {
            if imports.accepts(request) { imports.finish(request); selectedFile = nil }
        }
        do {
            let content = try await VisualFileImport.open(url)
            try Task.checkCancellation()
            guard imports.accepts(request), input == coordinator.explicitInputID else { return }
            switch content {
            case .image(let image): coordinator.openPicture(image, origin: .imported)
            case .video(let reference): coordinator.route = .init(kind: .video(reference))
            case .pdf(let reference): coordinator.route = .init(kind: .pdf(reference))
            case .text(let text, let note): coordinator.route = .init(kind: .text(text, note: note))
            }
        } catch { if !Task.isCancelled { imports.fail(error, for: request) } }
    }

    private var importFeedback: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showsProgress {
                ProgressView("Loading media…")
                Text("Cloud items may need time to download. You can cancel without changing your original.")
                    .font(.footnote).foregroundStyle(.secondary)
                Button("Cancel Import", role: .cancel) {
                    imports.cancel()
                    assetTask?.cancel()
                    pickerItems = []; selectedFile = nil
                }.frame(minHeight: 44).accessibilityIdentifier("cancel-media-import")
            }
            if let failure = imports.failure {
                Label("Couldn't import item", systemImage: "exclamationmark.triangle")
                    .font(.headline)
                Text(failure).accessibilityIdentifier("media-import-error")
                Text("Choose another item below to try again.").font(.footnote).foregroundStyle(.secondary)
                Button("Dismiss") { imports.dismissFailure() }
                    .frame(minHeight: 44).accessibilityIdentifier("dismiss-import-error")
            }
        }
    }

    private var introductionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("New to Cod?", systemImage: "pip.enter")
                .font(.headline.weight(.medium)).accessibilityAddTraits(.isHeader)
            Text("The guide shows everything Cod can float. It stays under the question mark, top right.")
                .font(.subheadline).foregroundStyle(.secondary)
            HStack(spacing: 16) {
                Button("Open the guide", action: showGuide)
                    .buttonStyle(CodActionStyle(emphasis: .secondary, compact: true))
                    .accessibilityIdentifier("open-introduction")
                Button("Not now") { settings.hasCompletedIntroduction = true }
                    .buttonStyle(.borderless).foregroundStyle(.secondary)
                    .frame(minHeight: 44).accessibilityIdentifier("dismiss-introduction")
            }
        }
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Float straight from Photos", systemImage: "square.and.arrow.up")
                .font(.headline.weight(.medium))
            Text("Add the Shortcut once, then use Photos → Share → Float with Cod.")
                .font(.subheadline).foregroundStyle(.secondary)
            if FloatShortcut.shareImage.fileURL != nil {
                Button {
                    installingShortcut = .shareImage
                } label: {
                    Label("Add Float with Cod", systemImage: "plus.circle.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(CodActionStyle(emphasis: .secondary))
                .accessibilityIdentifier("install-share-shortcut")
                Text(
                    "Choose Shortcuts, then Add Shortcut. The image input is ready to use."
                )
                .font(.footnote).foregroundStyle(.secondary)
            } else {
                NavigationLink("Open setup instructions") { OneTapFloatGuide() }
            }
            Button("Already set up? Hide this tip") { settings.hasDismissedFloatSetupTip = true }
                .font(.footnote).frame(minHeight: 44)
                .accessibilityIdentifier("hide-float-setup")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quickShare: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Shared image ready to retry", systemImage: "photo")
                .font(.subheadline.weight(.medium))
            Text(
                settings.useFloatNotification
                    ? "Tap Cod's notification or retry here. A newer share replaces this image."
                    : "Your last share is still here. Retry when ready; it won't restart on its own."
            )
            .font(.footnote).foregroundStyle(.secondary)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    retryButton
                    removeShareButton
                }
                VStack(alignment: .leading, spacing: 12) {
                    retryButton
                    removeShareButton
                }
            }
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
    }

    private func waitingLink(_ link: SharedLinkHandoff.Link) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Shared link ready to open", systemImage: "link")
                .font(.subheadline.weight(.medium))
            Text("\(link.url.host ?? link.url.absoluteString). It stays here for up to a day.")
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 12) {
                Button("Open Link") { coordinator.openSharedLink(link) }
                    .buttonStyle(CodActionStyle(compact: true))
                    .accessibilityIdentifier("open-waiting-link")
                Button("Remove", role: .destructive) { coordinator.discardWaitingLink() }
                    .buttonStyle(CodActionStyle(emphasis: .secondary, compact: true))
                    .accessibilityIdentifier("remove-waiting-link")
            }
            .disabled(coordinator.isWorking)
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var retryButton: some View {
        Button("Try Floating Again") { coordinator.receiveQuickShare(retry: true) }
            .buttonStyle(CodActionStyle(compact: true))
            .disabled(coordinator.isWorking)
    }
    private var removeShareButton: some View {
        Button("Remove", role: .destructive) { coordinator.discardQuickShare() }
            .buttonStyle(CodActionStyle(emphasis: .secondary, compact: true)).disabled(coordinator.isWorking)
    }

    /// Compatibility UI for existing user data, not a new-image inbox workflow.
    private var sharedImages: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Earlier shared images", systemImage: "tray").font(.headline)
            if let error = coordinator.sharedInboxError {
                Text(error).font(.footnote).foregroundStyle(.secondary)
                Button("Try loading earlier images again") { coordinator.refreshSharedImages() }
                    .frame(minHeight: 44)
            }
            ForEach(coordinator.sharedImages) { entry in
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        if let thumbnail = entry.thumbnail {
                            Image(uiImage: thumbnail).resizable().scaledToFit().frame(width: 64, height: 64)
                                .accessibilityLabel("Shared image preview")
                        } else {
                            Label("Unreadable image", systemImage: "photo.badge.exclamationmark")
                        }
                        Spacer()
                        Button(role: .destructive) {
                            coordinator.removeSharedImage(entry)
                        } label: {
                            Image(systemName: "trash").frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Remove this image from Cod's inbox")
                    }
                    HStack {
                        Button("Float") { coordinator.openSharedImage(entry, float: true) }.buttonStyle(
                            .borderedProminent
                        )
                        .tint(.codActionBackground).foregroundStyle(.white)
                        Button("Crop") { coordinator.openSharedImage(entry, float: false) }.buttonStyle(
                            .bordered)
                    }
                    .disabled(entry.thumbnail == nil || coordinator.isWorking)
                }
            }
            Text(
                "Kept from an earlier version. Remove them here; clearing history doesn't remove these copies."
            )
            .font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

/// A list row whose content sits straight on the page. The list still rounds
/// the row's corners, so the padding keeps them off the content.
private struct OpenRow: ViewModifier {
    static let captionInsets = EdgeInsets()
    var vertical: CGFloat = 12
    func body(content: Content) -> some View {
        content.padding(.vertical, vertical)
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
    }
}

/// Thumbnail loading is bounded by the store's cache.
struct SnapThumbnail: View {
    let snap: Snap
    @EnvironmentObject private var store: SnapStore
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(.tertiarySystemFill)
            if let image { Image(uiImage: image).resizable().scaledToFill() }
        }
        .task(id: snap.id) { image = store.thumbnail(for: snap) }
    }
}

/// Section titles on the Float tab.
struct SectionTitle: ViewModifier {
  func body(content: Content) -> some View {
    content.font(.title3.weight(.bold)).foregroundStyle(Color.primary).textCase(nil)
  }
}

private struct AppName: View {
    var body: some View {
        Text("Cod").font(.title.bold()).fixedSize().dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .accessibilityAddTraits(.isHeader)
    }
}
