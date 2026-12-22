import WebKit
import XCTest
@testable import Cod

/// Float on web pages: Cod's own web video screen and the Safari extension's
/// script, run in a real web view. Pages replace the Picture in Picture calls,
/// which simulators don't support.
@MainActor
final class WebFloatTests: XCTestCase {
  private var window: UIWindow!

  override func setUp() async throws {
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    window = UIWindow(windowScene: scene)
    window.rootViewController = UIViewController()
    window.isHidden = false
  }

  override func tearDown() async throws {
    window.isHidden = true
    window = nil
  }

  private func show(_ webView: WKWebView, html: String) async throws {
    webView.frame = window.bounds
    window.rootViewController?.view.addSubview(webView)
    webView.loadHTMLString("<!doctype html><html><body>\(html)</body></html>", baseURL: nil)
    try await Task.sleep(for: .milliseconds(100))
    try await wait { !webView.isLoading }
  }

  private func wait(_ seconds: TimeInterval = 8, until condition: () -> Bool) async throws {
    let end = Date().addingTimeInterval(seconds)
    while !condition(), Date() < end { try await Task.sleep(for: .milliseconds(20)) }
  }

  private let video = "<video style='width:320px;height:180px'></video>"
  private func replacing(_ request: String) -> String {
    """
    <script>
    HTMLVideoElement.prototype.play = () => Promise.resolve();
    HTMLVideoElement.prototype.requestPictureInPicture = \(request);
    </script>
    """
  }

  // MARK: Cod's web video screen

  private func outcome(_ html: String) async throws -> String? {
    let model = WebVideoModel()
    try await show(model.webView, html: html)
    model.error = "Earlier message"
    model.floatLargestVideo()
    try await wait { model.floatRequest == nil }
    XCTAssertNil(model.floatRequest, "The page answered")
    return model.error
  }

  func testEachResultOfFloatIsExplained() async throws {
    typealias Outcome = WebVideoModel.FloatOutcome
    let none = try await outcome("<p>Nothing here</p>")
    XCTAssertEqual(none, Outcome.none.message)
    let embedded = try await outcome("<iframe style='width:320px;height:180px'></iframe>")
    XCTAssertEqual(embedded, Outcome.embedded.message)
    let blocked = try await outcome(replacing("() => Promise.reject(new Error('no'))") + video)
    XCTAssertEqual(blocked, Outcome.blocked.message)
    let floated = try await outcome(replacing("() => Promise.resolve()") + video)
    XCTAssertNil(floated)
    let unsupported = try await outcome(
      "<script>HTMLVideoElement.prototype.requestPictureInPicture = undefined; HTMLVideoElement.prototype.webkitSetPresentationMode = undefined;</script>" + video)
    XCTAssertEqual(unsupported, Outcome.unsupported.message)
    XCTAssertEqual(Outcome(.success(17)), .unconfirmed, "An unknown answer isn't success")
  }

  func testAnAnswerFromThePreviousPageIsIgnored() async throws {
    let model = WebVideoModel()
    try await show(model.webView, html: replacing(
      "() => new Promise((_, reject) => setTimeout(() => reject(new Error('late')), 1500))") + video)
    model.floatLargestVideo()
    try await Task.sleep(for: .milliseconds(200))
    model.webView.loadHTMLString("<p>New page</p>", baseURL: nil)
    try await Task.sleep(for: .seconds(2))
    XCTAssertNil(model.error)
  }

  // MARK: Safari extension

  private func extensionPage(_ html: String, showButton: Bool = true) async throws -> WKWebView {
    let configuration = WKWebViewConfiguration()
    let stub = """
      window.browser = {
        storage: {
          local: { get: () => Promise.resolve({ showButton: \(showButton) }) },
          onChanged: { addListener: (listener) => { window.changeSetting = listener; } },
        },
        runtime: { onMessage: { addListener: (listener) => { window.sendToPage = listener; } } },
      };
      window.reads = 0;
      const measure = Element.prototype.getBoundingClientRect;
      Element.prototype.getBoundingClientRect = function () { window.reads++; return measure.call(this); };
      window.timers = 0;
      const start = window.setInterval, stop = window.clearInterval;
      window.setInterval = (...rest) => { window.timers++; return start(...rest); };
      window.clearInterval = (id) => { window.timers--; stop(id); };
      """
    let script = try XCTUnwrap(WebVideoModel.floatButtonScript)
    configuration.userContentController.addUserScript(
      .init(source: stub, injectionTime: .atDocumentStart, forMainFrameOnly: true))
    configuration.userContentController.addUserScript(
      .init(source: script, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
    let webView = WKWebView(frame: .zero, configuration: configuration)
    try await show(webView, html: html)
    return webView
  }

  private func run(_ body: String, in webView: WKWebView) async throws -> Any? {
    try await webView.callAsyncJavaScript(body, arguments: [:], in: nil, contentWorld: .page)
  }

  private func popupOutcome(_ webView: WKWebView) async throws -> String? {
    try await run("return (await window.sendToPage({ type: 'cod-float-largest' })).outcome;", in: webView) as? String
  }

  func testThePopupHearsWhatHappenedWithOrWithoutButtons() async throws {
    for showButton in [true, false] {
      let blocked = try await popupOutcome(extensionPage(
        replacing("() => Promise.reject(new Error('no'))") + video, showButton: showButton))
      XCTAssertEqual(blocked, "blocked")
      let floated = try await popupOutcome(extensionPage(
        replacing("() => Promise.resolve()") + video, showButton: showButton))
      XCTAssertEqual(floated, "ok")
      let none = try await popupOutcome(extensionPage("<p>Nothing</p>", showButton: showButton))
      XCTAssertEqual(none, "none")
    }
  }

  func testTurningButtonsOffStopsAllLayoutWork() async throws {
    let page = try await extensionPage(replacing("() => Promise.resolve()") + video + "<div style='height:4000px'></div>")
    let count = "return document.querySelectorAll('[data-cod-float]').length;"
    let pause = "await new Promise((done) => setTimeout(done, 400));"
    let shown = try await run(pause + count, in: page) as? Int
    XCTAssertEqual(shown, 1)
    let timerOn = try await run("return window.timers;", in: page) as? Int
    XCTAssertEqual(timerOn, 1)

    let scrolling = "for (let y = 0; y < 10; y++) { scrollTo(0, y * 5); await new Promise((done) => setTimeout(done, 30)); }"
    let off = try await run(
      "window.changeSetting({ showButton: { newValue: false } });" + pause + "window.reads = 0;" + scrolling
        + "return [window.reads, window.timers, document.querySelectorAll('[data-cod-float]').length];", in: page) as? [Int]
    XCTAssertEqual(off, [0, 0, 0], "No measuring, polling or buttons")

    let on = try await run("window.changeSetting({ showButton: { newValue: true } });" + pause + count, in: page) as? Int
    XCTAssertEqual(on, 1)
  }

  func testVideosOffScreenAreNotPolled() async throws {
    let page = try await extensionPage(
      replacing("() => Promise.resolve()") + "<div style='height:4000px'></div>" + video)
    let pause = "await new Promise((done) => setTimeout(done, 400));"
    let away = try await run(pause + "return window.timers;", in: page) as? Int
    XCTAssertEqual(away, 0)
    let near = try await run("scrollTo(0, 4000);" + pause
      + "return [window.timers, document.querySelector('[data-cod-float]').style.display];", in: page) as? [Any]
    XCTAssertEqual(near?.first as? Int, 1)
    XCTAssertEqual(near?.last as? String, "block")
    let removed = try await run("document.querySelector('video').remove();" + pause
      + "return [window.timers, document.querySelectorAll('[data-cod-float]').length];", in: page) as? [Int]
    XCTAssertEqual(removed, [0, 0])
  }
}
