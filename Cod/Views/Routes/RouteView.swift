import SwiftUI
#if canImport(Translation)
import Translation
#endif

/// Everything an action might need to put on screen after it runs.
struct RouteView: View {
    let route: CaptureCoordinator.Route

    @EnvironmentObject private var coordinator: CaptureCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        switch route.kind {
        case let .share(items):
            ShareSheet(items: items)
                .ignoresSafeArea()

        case let .barcodes(hits):
            BarcodeResultsView(hits: hits)

        case let .translate(text):
            TranslateResultView(text: text)

        case let .annotate(image):
            AnnotateView(image: image) { edited in
                UIPasteboard.general.image = edited
                coordinator.toast = .success("Edited image copied")
                dismiss()
            }

        case let .tool(session):
            NavigationStack { FloatingToolSessionView(session: session) }

        case let .pdf(reference):
            NavigationStack { PDFReferenceView(reference: reference) }

        case let .video(reference, autoFloat):
            NavigationStack { FloatingVideoView(reference: reference, autoFloat: autoFloat) }
        case let .picture(image, origin):
            NavigationStack { PictureView(image: image, origin: origin) }
        case let .newTool(kind):
            NavigationStack { FloatingToolEditor(kind: kind) }
        case .newText:
            NavigationStack { FloatingTextView() }
        case .safariGuide:
            NavigationStack {
                SafariVideoGuide()
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { dismiss() } } }
            }
        case let .readable(image):
            NavigationStack { ReadableImageView(image: image) }
        case let .editor(configuration):
            NavigationStack {
                // A script needs the editor that can change its text.
                if configuration.kind == .teleprompter {
                    FloatingTextView(recent: configuration)
                } else {
                    FloatingToolEditor(configuration: configuration)
                }
            }
        case .nowFloating:
            NavigationStack { NowFloatingView() }
        case let .saved(reference):
            NavigationStack { SavedReferenceEditor(reference: reference) }
        case let .web(url):
            NavigationStack { WebVideoView(initialURL: url) }
        case let .text(text, teleprompter, note):
            NavigationStack {
                FloatingTextView(initialText: text, teleprompter: teleprompter, importNote: note)
                    .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            }

        }
    }
}

// MARK: - Share

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

// MARK: - Barcodes

struct BarcodeResultsView: View {
    let hits: [Recognizer.BarcodeHit]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(hits) { hit in
                        BarcodePayloadRow(payload: hit.payload, symbology: hit.symbology)
                    }
                }
                .padding(16)
            }
            .background(Color.codPage)
            .navigationTitle(hits.count == 1 ? "1 Code" : "\(hits.count) Codes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Translate

struct TranslateResultView: View {
    let text: String
    @State private var showTranslation = false
    /// Set when the system translator's Replace with Translation is chosen.
    @State private var translated: String?
    @EnvironmentObject private var coordinator: CaptureCoordinator
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(translated ?? text)
                        .font(.callout)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("translate-text")

                    Button {
                        coordinator.route = .init(kind: .text(translated ?? text))
                    } label: {
                        Label(translated == nil ? "Float as Text Card" : "Float Translation",
                              systemImage: "pip.enter")
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(CodActionStyle())
                    .accessibilityIdentifier("translate-float")

                    if systemTranslationAvailable {
                        Text(translated == nil
                             ? "Tap Translate, then Replace with Translation to float the translated text."
                             : "Showing the translation. Tap Translate again to change language.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    if !systemTranslationAvailable {
                        Text("Select the text above and choose Translate from the menu to use the system translator.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(16)
            }
            .background(Color.codPage)
            .navigationTitle("Translate")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } }
                if systemTranslationAvailable {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Translate") { showTranslation = true }
                    }
                }
            }
            .modifier(SystemTranslationModifier(isPresented: $showTranslation, text: text) { translated = $0 })
        }
        .presentationDetents([.medium, .large])
    }

    private var systemTranslationAvailable: Bool {
        if #available(iOS 17.4, *) { return true }
        return false
    }
}

/// Wraps `translationPresentation`, which only exists on iOS 17.4+.
private struct SystemTranslationModifier: ViewModifier {
    @Binding var isPresented: Bool
    let text: String
    var replace: (String) -> Void

    func body(content: Content) -> some View {
        #if canImport(Translation)
        if #available(iOS 17.4, *) {
            content.translationPresentation(isPresented: $isPresented, text: text, replacementAction: replace)
        } else {
            content
        }
        #else
        content
        #endif
    }
}
