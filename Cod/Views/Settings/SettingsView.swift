import StoreKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: SnapStore
    @EnvironmentObject private var coordinator: CaptureCoordinator
    @StateObject private var savedReferences = SavedReferenceStore.shared
    @ObservedObject private var tools = RecentFloats.shared
    @ObservedObject private var links = RecentLinks.shared
    @State private var isEnablingNotifications = false
    @State private var confirmClearHistory = false
    @State private var pendingHistoryLimit: HistoryLimit?
    @State private var historyDiskUsage: Int64?
    @ObservedObject private var pro = ProStore.shared
    @ObservedObject private var homePhotos = HomePhotos.shared
    @Environment(\.openURL) private var openURL
    @State private var managingSubscription = false
    @State private var isRestoring = false

    var body: some View {
        NavigationStack {
            CodForm {
                proSection
                floatingSection
                editorSection
                recentsSection
                aboutSection
            }
            .codFormStyle()
            .floatingBar()
            .navigationTitle("Settings")
            .confirmationDialog(
                "Clear Recents?", isPresented: $confirmClearHistory, titleVisibility: .visible
            ) {
                if recentCount > 0 {
                    Button("Clear Recent History (\(recentCount))", role: .destructive) {
                        cleaner.clearRecents(inUse: coordinator.pip.toolSession?.configuration)
                    }
                }
                Button("Delete Everything, Including Starred", role: .destructive) {
                    do { try cleaner.deleteEverything(inUse: coordinator.pip.toolSession?.configuration) }
                    catch { coordinator.toast = .failure("Couldn't clear saved cards", error.localizedDescription) }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "Clear Recent History removes images, videos, tools, scripts, documents and web links. It keeps starred items and saved cards. Delete Everything removes those too. Your unfinished Text draft, originals in Photos or Files and pending shares aren't deleted."
                )
            }
            .confirmationDialog(
                "Remove older saved history?",
                isPresented: Binding(
                    get: { pendingHistoryLimit != nil },
                    set: { if !$0 { pendingHistoryLimit = nil } }
                ), titleVisibility: .visible
            ) {
                if let limit = pendingHistoryLimit {
                    Button(
                        "Remove \(removalCount(for: limit)) Items",
                        role: .destructive
                    ) {
                        applyHistoryLimit(limit)
                        pendingHistoryLimit = nil
                    }
                }
                Button("Cancel", role: .cancel) { pendingHistoryLimit = nil }
            } message: {
                Text(
                    "Reducing the history limit removes older images and videos saved in Cod. Choosing Off removes them all, and web links too. Recent tools stay. Starred items, Photos and pending shares aren't removed."
                )
            }
        }
    }

    // MARK: - Floating

    private var floatingSection: some View {
        Section("Floating") {
            SettingToggle(
                "One tap float", icon: "bolt", detail: "Skips cropping for pasted and shared images",
                isOn: Binding(get: { settings.oneTapFloat }, set: { settings.setOneTapFloat($0) }))
            SettingToggle(
                "Tap notification to float", icon: "bell", detail: "After Share → Cod, a notification floats the image",
                isOn: notificationChoice)
                .disabled(isEnablingNotifications)
            if let error = settings.sharePreferenceError {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
            SettingToggle(
                "Show my photos", icon: "photo.on.rectangle", detail: "Your newest ones on the Float tab. They stay on this iPhone",
                isOn: $settings.showsOwnPhotos)
                .accessibilityIdentifier("show-own-photos")
                .onChange(of: settings.showsOwnPhotos) { _, shows in homePhotos.refresh(enabled: shows) }
            if settings.showsOwnPhotos, !homePhotos.hasFullAccess {
                Button(homePhotos.status == .notDetermined ? "Allow Photos" : "Allow Full Access in iPhone Settings") {
                    if homePhotos.status == .notDetermined {
                        Task { await homePhotos.requestAccess(enabled: settings.showsOwnPhotos) }
                    } else if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .accessibilityIdentifier("settings-allow-photos")
            }
            SettingToggle(
                "Keep other audio playing", icon: "speaker.wave.2", detail: "If the window closes when you leave Cod, turn this off",
                isOn: $settings.keepOtherAudioPlaying)
        }
    }

    private var notificationChoice: Binding<Bool> {
        Binding(
            get: { settings.useFloatNotification },
            set: { enabled in
                if !enabled {
                    settings.setUseFloatNotification(false)
                    ShareFloatNotifications().remove()
                } else {
                    isEnablingNotifications = true
                    Task { @MainActor in
                        defer { isEnablingNotifications = false }
                        do {
                            if try await ShareFloatNotifications().requestPermission() {
                                settings.setUseFloatNotification(true)
                            } else {
                                settings.sharePreferenceError =
                                    "Allow notifications for Cod in iPhone Settings to use this launch option."
                            }
                        } catch { settings.sharePreferenceError = error.localizedDescription }
                    }
                }
            })
    }

    // MARK: - Cropping and text

    private var editorSection: some View {
        Section("Cropping and text") {
            NavigationLink { NewScreenshotsView() } label: {
                SettingValue("New screenshots", icon: "camera.viewfinder", value: settings.watchScreenshots ? "On" : "Off")
            }
            NavigationLink { CropEditorSettingsView() } label: {
                SettingValue("Crop editor", icon: "crop", value: "\(settings.visibleActions.count) actions")
            }
            NavigationLink { TextRecognitionView() } label: {
                SettingValue("Text recognition", icon: "text.viewfinder", value: settings.ocrAccuracy.label)
            }
        }
    }

    // MARK: - Recents

    private var recentsSection: some View {
        Section {
            Picker(
                "Keep",
                selection: Binding(
                    get: { settings.historyLimit },
                    set: { limit in
                        if removalCount(for: limit) > 0 {
                            pendingHistoryLimit = limit
                        } else {
                            applyHistoryLimit(limit)
                        }
                    }
                )
            ) {
                ForEach(HistoryLimit.allCases) { limit in
                    Text(limit.label).tag(limit)
                }
            }
            .accessibilityIdentifier("history-limit")

            HStack {
                Text("History on disk")
                Spacer()
                Text(historyDiskUsage.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) } ?? "Calculating…")
                    .foregroundStyle(.secondary)
            }
            .task(id: store.snaps.map(\.id) + tools.items.map(\.id)) {
                let bytes = await store.diskUsage() + Task.detached { Slideshow.diskUsage() }.value
                guard !Task.isCancelled else { return }
                historyDiskUsage = bytes
            }

            Button("Clear Recents…", role: .destructive) { confirmClearHistory = true }
                .disabled(!cleaner.hasAnything)
                .accessibilityIdentifier("clear-history")

            NavigationLink { PhotosAlbumView() } label: {
                SettingValue("Save to an album", icon: nil, value: settings.saveToDedicatedAlbum ? settings.albumName : "Off")
            }
        } header: {
            Text("Recents")
        } footer: {
            Text("Kept on this iPhone, and may be in its backups. The limit covers images and videos. Starred items, named cards and presets stay until you delete them.")
        }
    }

    private var recentLinkCount: Int { links.items.filter { !$0.isStarred }.count }
    private var recentCount: Int {
        store.historyCount + recentLinkCount + tools.items.filter { !$0.isStarred }.count
    }
    private func removalCount(for limit: HistoryLimit) -> Int {
        HistoryRetentionPolicy.removalCount(total: store.historyCount, limit: limit)
            + (limit == .off ? recentLinkCount : 0)
    }

    private var cleaner: RecentsCleaner { RecentsCleaner(snaps: store, references: savedReferences) }

    private func applyHistoryLimit(_ limit: HistoryLimit) {
        settings.historyLimit = limit
        store.trim(to: limit)
        if limit == .off { links.clearUnstarred() }
    }

    // MARK: - Pro

    private var proSection: some View {
        Section {
            #if DEBUG && !targetEnvironment(simulator)
            Toggle("Unlock Pro for testing", isOn: $pro.isUnlockedForTesting)
            #endif
            if pro.isPro {
                LabeledContent("Cod Pro", value: pro.access.isPro ? pro.access.summary : "Unlocked for testing")
                    .accessibilityIdentifier("settings-pro-status")
                if pro.canManageSubscription {
                    Button("Manage Subscription") { managingSubscription = true }
                        .accessibilityIdentifier("settings-manage-subscription")
                }
                if pro.hasActiveSubscription {
                    Button("Upgrade to Lifetime") { coordinator.proPrompt = .init(feature: nil) }
                }
            } else {
                Button { coordinator.proPrompt = .init(feature: nil) } label: {
                    CodRowLabel("Cod Pro", systemImage: "sparkles",
                                detail: pro.trial.map { "Try it free for \($0.phrase)" } ?? "Float tools, text, videos and PDFs")
                }
                .accessibilityIdentifier("settings-pro")
                Button(isRestoring ? "Restoring…" : "Restore Purchases") {
                    Task {
                        isRestoring = true
                        defer { isRestoring = false }
                        do {
                            try await pro.restore()
                            coordinator.toast = pro.isPro
                                ? .info("Cod Pro restored", pro.access.summary)
                                : .info("Nothing to restore", "No Cod Pro purchase was found for this Apple Account.")
                        } catch { coordinator.toast = .failure("Couldn't restore", error.localizedDescription) }
                    }
                }
                .disabled(isRestoring)
                .accessibilityIdentifier("settings-restore")
            }
        } footer: {
            if !pro.isPro {
                Text("Cropping and floating images, Timer, Stopwatch, Current Time, the image and screenshot Shortcuts, Copy Text, Translate and Scan Code are always free. Other Shortcuts need Pro when what they float does.")
            } else if let note = pro.lifetimeRenewalNote {
                Text(note).accessibilityIdentifier("settings-lifetime-renewal-note")
            }
        }
        .manageSubscriptionsSheet(isPresented: $managingSubscription)
    }

    // MARK: - About

    private var aboutSection: some View {
        Section {
            NavigationLink {
                CapabilitiesView()
            } label: {
                CodRowLabel("What Cod can and can't do", systemImage: "info.circle")
            }
            NavigationLink {
                PrivacyView()
            } label: {
                CodRowLabel("Privacy", systemImage: "hand.raised")
            }
            LabeledContent(
                "Version",
                value:
                    "\(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—") (\(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"))"
            )
        }
    }
}

// MARK: - Rows

/// A switch that explains itself, so sections need no paragraph below them.
private struct SettingToggle: View {
    let title: String
    let icon: String
    let detail: String
    @Binding var isOn: Bool

    init(_ title: String, icon: String, detail: String, isOn: Binding<Bool>) {
        self.title = title
        self.icon = icon
        self.detail = detail
        _isOn = isOn
    }

    var body: some View {
        Toggle(isOn: $isOn) { CodRowLabel(title, systemImage: icon, detail: detail) }
            .accessibilityLabel(title)
            .accessibilityHint(detail)
    }
}

/// A row that opens a page, with what's chosen there now.
private struct SettingValue: View {
    let title: String
    let icon: String?
    let value: String

    init(_ title: String, icon: String?, value: String) {
        self.title = title
        self.icon = icon
        self.value = value
    }

    var body: some View {
        LabeledContent {
            Text(value).lineLimit(1)
        } label: {
            if let icon { CodRowLabel(title, systemImage: icon) } else { Text(title) }
        }
    }
}

// MARK: - New screenshots

private struct NewScreenshotsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        CodForm {
            Section {
                Toggle("Offer new screenshots on launch", isOn: $settings.watchScreenshots)
                Picker("When offering a new screenshot", selection: $settings.arrivalMode) {
                    ForEach(ArrivalMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                if settings.arrivalMode == .instant {
                    Picker("Instant action", selection: $settings.instantAction) {
                        ForEach(SnapAction.availableCases) { action in
                            Label(action.title, systemImage: action.systemImage).tag(action)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Capture delay")
                        Spacer()
                        Text(settings.captureDelay == 0 ? "None" : String(format: "%.1fs", settings.captureDelay))
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $settings.captureDelay, in: 0...2, step: 0.1)
                }
            } footer: {
                Text(
                    "These options apply to automatic screenshot offers. Explicit Float and Crop buttons and Shortcuts always do the action you choose. \(settings.arrivalMode.detail)"
                )
            }
        }
        .codFormStyle()
        .navigationTitle("New Screenshots")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Crop editor

private struct CropEditorSettingsView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        CodForm {
            Section {
                NavigationLink { ActionOrderView() } label: {
                    LabeledContent("Action bar", value: "\(settings.visibleActions.count) shown")
                }
            } footer: {
                Text("Choose actions for Cod's own crop editor. The share-sheet crop screen only offers Float.")
            }
            Section {
                Toggle("Detect blocks to tap", isOn: $settings.smartRegions)
                Toggle("Magnifier while dragging", isOn: $settings.showMagnifier)
                Toggle("Haptics", isOn: $settings.hapticsEnabled)
            } footer: {
                Text("Block detection outlines paragraphs and cards so you can snap the selection onto one with a single tap.")
            }
        }
        .codFormStyle()
        .navigationTitle("Crop Editor")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Text recognition

private struct TextRecognitionView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        CodForm {
            Section {
                Picker("Accuracy", selection: $settings.ocrAccuracy) {
                    ForEach(OCRAccuracy.allCases) { level in
                        Text(level.label).tag(level)
                    }
                }
                .pickerStyle(.segmented)

                NavigationLink {
                    OCRLanguageView()
                } label: {
                    HStack {
                        Text("Languages")
                        Spacer()
                        Text(
                            settings.ocrLanguages.isEmpty
                                ? "Automatic" : settings.ocrLanguages.joined(separator: ", ")
                        )
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    }
                }

                Toggle("Language correction", isOn: $settings.ocrLanguageCorrection)
            } footer: {
                Text(settings.ocrAccuracy.detail)
            }
        }
        .codFormStyle()
        .navigationTitle("Text Recognition")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Photos album

private struct PhotosAlbumView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        CodForm {
            Section {
                Toggle("Save to a dedicated album", isOn: $settings.saveToDedicatedAlbum)
                if settings.saveToDedicatedAlbum {
                    HStack {
                        Text("Album name")
                        Spacer()
                        TextField("Cod", text: $settings.albumName)
                            .multilineTextAlignment(.trailing)
                            .foregroundStyle(.secondary)
                    }
                }
            } footer: {
                Text("Dedicated albums require Full Photos Access. With Limited or Add-Only access, Cod saves to Recents instead.")
            }
        }
        .codFormStyle()
        .navigationTitle("Save to an Album")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Action ordering

struct ActionOrderView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        CodList {
            Section {
                ForEach(settings.actionOrder) { action in
                    HStack(spacing: 12) {
                        Image(systemName: action.systemImage)
                            .font(.body).foregroundStyle(.secondary)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(action.title).font(.body)
                            Text(action.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        Toggle(
                            "",
                            isOn: Binding(
                                get: { settings.enabledActions.contains(action) },
                                set: { isOn in
                                    if isOn {
                                        settings.enabledActions.insert(action)
                                    } else {
                                        settings.enabledActions.remove(action)
                                    }
                                }
                            )
                        )
                        .labelsHidden()
                        .accessibilityLabel("Show \(action.title) in action bar")
                    }
                }
                .onMove { source, destination in
                    settings.actionOrder.move(fromOffsets: source, toOffset: destination)
                }
            } footer: {
                Text("These actions appear in Cod's crop editor, not in the share sheet. Drag to reorder.")
            }

            Section {
                Button("Reset to Defaults") { settings.resetActions() }
            }
        }
        .environment(\.editMode, .constant(.active))
        .codFormStyle()
        .navigationTitle("Action Bar")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - OCR languages

struct OCRLanguageView: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var available: [String] = []

    var body: some View {
        CodList {
            Section {
                ForEach(available, id: \.self) { code in
                    Button {
                        toggle(code)
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(displayName(for: code))
                                Text(code)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if settings.ocrLanguages.contains(code) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                                    .fontWeight(.semibold)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            } footer: {
                Text(
                    "Vision tries the selected languages in order. Fewer languages means faster, more accurate recognition."
                )
            }
        }
        .codFormStyle()
        .navigationTitle("Languages")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            guard available.isEmpty else { return }
            available = Recognizer.supportedLanguages
        }
    }

    private func toggle(_ code: String) {
        if let index = settings.ocrLanguages.firstIndex(of: code) {
            // Keep at least one language selected.
            guard settings.ocrLanguages.count > 1 else { return }
            settings.ocrLanguages.remove(at: index)
        } else {
            settings.ocrLanguages.append(code)
        }
        Haptics.selectionChanged()
    }

    private func displayName(for code: String) -> String {
        Locale.current.localizedString(forIdentifier: code) ?? code
    }
}

// MARK: - Capabilities

struct CapabilitiesView: View {
    @EnvironmentObject private var pip: PiPPinController

    var body: some View {
        CodList {
            Section {
                CodRowLabel("Pictures, videos and GIFs", systemImage: "photo.on.rectangle")
                CodRowLabel("PDFs, documents, notes and scripts", systemImage: "doc.text")
                CodRowLabel("Timers, clocks and live readings", systemImage: "timer")
                CodRowLabel("Start in one gesture", systemImage: "hand.tap", detail: "Back Tap and Shortcuts")
            } header: { Text("Float over other apps") } footer: {
                if !pip.isSupported { Text("This device doesn't support Picture in Picture, so Cod can't float here.") }
            }
            Section("Crop and read") {
                CodRowLabel("Crop any part of a screenshot", systemImage: "crop", detail: "The image stays frozen while you select")
                CodRowLabel("Read text in pictures", systemImage: "text.viewfinder", detail: "Choose the languages and accuracy")
                CodRowLabel("Scan QR codes and barcodes", systemImage: "qrcode.viewfinder")
            }
            Section("Keep") {
                CodRowLabel("Recents you can search by text", systemImage: "clock.arrow.circlepath")
                CodRowLabel("Your own Photos album", systemImage: "rectangle.stack")
                CodRowLabel("Images shared from other apps", systemImage: "square.and.arrow.down")
            }
            Section {
                limit("Drawing a crop box over another app", "Take a screenshot, then crop it in Cod")
                limit("Freezing another app's screen", "A screenshot holds it still")
                limit("Replacing the screenshot buttons", "Use Back Tap or the Action Button")
                limit("Catching every screenshot by itself", "Cod can offer new ones when you open it")
                limit("Several floating windows at once", "An image set steps through several pictures")
            } header: { Text("What iOS doesn't allow") } footer: {
                VStack(spacing: 28) {
                    Text("Cod floats with Picture in Picture, and only one window can be active at a time. New windows start while Cod is open. iOS controls the window's look and resizing, and Cod can't return you to the app you came from.")
                    Text("Inspired by Snapper.").frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .codFormStyle()
        .navigationTitle("What Cod Can and Can't Do")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func limit(_ title: String, _ instead: String) -> some View {
        CodRowLabel(title, systemImage: "minus.circle", detail: instead)
    }
}
