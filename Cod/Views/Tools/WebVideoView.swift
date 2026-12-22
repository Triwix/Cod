import SwiftUI
import WebKit

/// A small web view for floating a web video: open a link, start the video,
/// then tap Float (or the Float button on the video). WebKit's own Picture in
/// Picture plays it, so the page and its controls behave as in Safari.
/// Keep this screen open while the video floats.
struct WebVideoView: View {
  var initialURL: URL?

  @Environment(\.dismiss) private var dismiss
  @StateObject private var model = WebVideoModel()
  @ObservedObject private var links = RecentLinks.shared
  @State private var address = ""
  @FocusState private var editingAddress: Bool

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Button { model.webView.goBack() } label: { Image(systemName: "chevron.backward") }
          .disabled(!model.canGoBack).accessibilityLabel("Back")
        Button { model.webView.goForward() } label: { Image(systemName: "chevron.forward") }
          .disabled(!model.canGoForward).accessibilityLabel("Forward")
        TextField("Paste a video link", text: $address)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .keyboardType(.URL)
          .submitLabel(.go)
          .focused($editingAddress)
          .onSubmit(open)
          .padding(.horizontal, 12).frame(minHeight: 40)
          .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .accessibilityIdentifier("web-address")
        if editingAddress || model.url == nil {
          Button("Go", action: open)
            .disabled(WebVideoLink.url(from: address) == nil)
            .accessibilityIdentifier("web-go")
        } else {
          Button { model.webView.reload() } label: { Image(systemName: "arrow.clockwise") }
            .accessibilityLabel("Reload")
        }
      }
      .padding(.horizontal, 16).padding(.vertical, 10)
      if let error = model.error {
        Text(error).font(.footnote).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
          .accessibilityIdentifier("web-error")
      } else if model.url != nil {
        Text("Start the video, then tap Float. Keep this screen open while it floats.")
          .font(.footnote).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.bottom, 8)
      }
      ZStack {
        WebVideoContainer(model: model)
        if model.url == nil {
          VStack(spacing: 10) {
            Image(systemName: "play.rectangle.on.rectangle").font(.largeTitle).foregroundStyle(.secondary)
            Text("Paste a link to a page with a video, such as YouTube or Vimeo. Start the video, then tap Float.")
              .multilineTextAlignment(.center).foregroundStyle(.secondary)
            if !links.items.isEmpty {
              VStack(alignment: .leading, spacing: 0) {
                Text("Recent").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                  .padding(.bottom, 6)
                ForEach(links.items.prefix(5)) { link in
                  Button {
                    address = link.url.absoluteString
                    editingAddress = false
                    model.load(link.url)
                  } label: {
                    VStack(alignment: .leading, spacing: 2) {
                      Text(link.displayTitle).lineLimit(1)
                      if let host = link.host { Text(host).font(.footnote).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                  }
                  .buttonStyle(.plain)
                  .accessibilityIdentifier("web-recent-link")
                }
              }
              .padding(.top, 16)
            }
          }
          .padding(32)
          .frame(maxHeight: .infinity, alignment: .top)
          .background(Color(.systemBackground))
          .accessibilityIdentifier("web-empty")
        }
      }
    }
    .navigationTitle(model.title.isEmpty ? "Web Video" : model.title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
      ToolbarItem(placement: .topBarTrailing) {
        Button { model.floatLargestVideo() } label: { Label("Float", systemImage: "pip.enter") }
          .disabled(model.url == nil)
          .accessibilityIdentifier("web-float")
      }
    }
    .onAppear {
      guard model.url == nil else { return }
      if let initialURL {
        address = initialURL.absoluteString
        model.load(initialURL)
      } else {
        editingAddress = true
      }
    }
    .onChange(of: model.url) { _, url in if let url, !editingAddress { address = url.absoluteString } }
  }

  private func open() {
    guard let url = WebVideoLink.url(from: address) else {
      model.error = "That doesn't look like a web address."
      return
    }
    editingAddress = false
    model.load(url)
  }
}

@MainActor
final class WebVideoModel: NSObject, ObservableObject, WKNavigationDelegate {
  let webView: WKWebView
  @Published var url: URL?
  @Published var title = ""
  @Published var canGoBack = false
  @Published var canGoForward = false
  @Published var error: String?
  private var observations: [NSKeyValueObservation] = []
  /// The Float tap still waiting for the page's answer.
  private(set) var floatRequest: UUID?

  override init() {
    let configuration = WKWebViewConfiguration()
    configuration.allowsInlineMediaPlayback = true
    configuration.allowsPictureInPictureMediaPlayback = true
    configuration.websiteDataStore = .nonPersistent()
    if let script = Self.floatButtonScript {
      configuration.userContentController.addUserScript(
        WKUserScript(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
    }
    webView = WKWebView(frame: .zero, configuration: configuration)
    webView.allowsBackForwardNavigationGestures = true
    super.init()
    webView.navigationDelegate = self
    observations = [
      webView.observe(\.url) { [weak self] view, _ in Task { @MainActor in self?.url = view.url ?? self?.url } },
      webView.observe(\.title) { [weak self] view, _ in
        Task { @MainActor in
          self?.title = view.title ?? ""
          if let url = view.url, let title = view.title { RecentLinks.shared.setTitle(title, for: url) }
        }
      },
      webView.observe(\.canGoBack) { [weak self] view, _ in Task { @MainActor in self?.canGoBack = view.canGoBack } },
      webView.observe(\.canGoForward) { [weak self] view, _ in
        Task { @MainActor in self?.canGoForward = view.canGoForward }
      },
    ]
  }

  /// The Safari extension's content script also adds a Float button over
  /// videos here. It finds no extension storage, so the button stays on.
  static let floatButtonScript: String? = Bundle.main.url(forResource: "content", withExtension: "js")
    .flatMap { try? String(contentsOf: $0, encoding: .utf8) }

  func load(_ url: URL) {
    error = nil
    floatRequest = nil
    self.url = url
    RecentLinks.shared.record(url)
    webView.load(URLRequest(url: url))
  }

  /// What came of a tap on Float. The raw values are the script's answers.
  enum FloatOutcome: String {
    case ok, none, embedded, unsupported, blocked, unconfirmed

    var message: String? {
      switch self {
      case .ok: return nil
      case .none: return "No video found on this page yet. Start the video, then tap Float."
      case .embedded:
        return "This video is in an embedded player. Start it, then tap the Float button on the video."
      case .unsupported: return "This video can't float."
      case .blocked:
        return "This site didn't allow the video to float. Try the Float button on the video, or the video's own Picture in Picture button."
      case .unconfirmed:
        return "If the video isn't floating, try the Float button on the video, or the video's own Picture in Picture button."
      }
    }

    init(_ result: Result<Any, Error>) {
      guard case .success(let value) = result else { self = .blocked; return }
      self = (value as? String).flatMap(FloatOutcome.init) ?? .unconfirmed
    }
  }

  /// The body of an async function, as `callAsyncJavaScript` expects: its own
  /// `return` is the answer.
  static let floatScript = """
    const area = (element) => {
      const rect = element.getBoundingClientRect();
      return rect.width * rect.height;
    };
    const canFloat = (video) => typeof video.requestPictureInPicture === 'function'
      || typeof video.webkitSetPresentationMode === 'function';
    const videos = [...document.querySelectorAll('video')].sort((a, b) => area(b) - area(a));
    if (!videos.length) {
      const frames = [...document.querySelectorAll('iframe')];
      return frames.some((frame) => area(frame) >= 200 * 110) ? 'embedded' : 'none';
    }
    const video = videos.find(canFloat);
    if (!video) return 'unsupported';
    if (video.disablePictureInPicture) video.disablePictureInPicture = false;
    if (video.paused) { try { await video.play(); } catch (_) {} }
    try {
      if (typeof video.requestPictureInPicture === 'function') {
        await video.requestPictureInPicture();
        return 'ok';
      }
      video.webkitSetPresentationMode('picture-in-picture');
    } catch (_) { return 'blocked'; }
    for (let i = 0; i < 10; i++) {
      if (video.webkitPresentationMode === 'picture-in-picture') return 'ok';
      await new Promise((resolve) => setTimeout(resolve, 100));
    }
    return 'unconfirmed';
    """

  /// Floats the largest video on the page. WebKit runs app-evaluated scripts
  /// as a user action, which video playback and Picture in Picture require
  /// (checked in the simulator: the video starts; PiP itself needs a phone).
  func floatLargestVideo() {
    // The page the video is on now, which may not be the one first opened.
    if let current = webView.url { RecentLinks.shared.record(current, title: webView.title ?? "") }
    let request = UUID()
    floatRequest = request
    webView.callAsyncJavaScript(Self.floatScript, arguments: [:], in: nil, in: .page) { [weak self] result in
      Task { @MainActor in
        // Another page or a newer tap has taken over.
        guard let self, self.floatRequest == request else { return }
        self.floatRequest = nil
        self.error = FloatOutcome(result).message
      }
    }
  }

  nonisolated func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
    Task { @MainActor in
      self.floatRequest = nil
      self.error = nil
    }
  }

  nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    Task { @MainActor in self.report(error) }
  }

  nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
    Task { @MainActor in self.report(error) }
  }

  private func report(_ error: Error) {
    let nsError = error as NSError
    guard nsError.code != NSURLErrorCancelled else { return }
    self.error = error.localizedDescription
  }
}

private struct WebVideoContainer: UIViewRepresentable {
  let model: WebVideoModel
  func makeUIView(context: Context) -> WKWebView { model.webView }
  func updateUIView(_ uiView: WKWebView, context: Context) {}
}
