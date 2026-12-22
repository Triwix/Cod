import XCTest
@testable import Cod

/// Remembered video playback, web links in Recents, Shortcuts actions and
/// document text for the teleprompter.
@MainActor
final class Build37Tests: XCTestCase {
  private var suite: String!
  private var defaults: UserDefaults!

  override func setUp() {
    super.setUp()
    suite = "Build37-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suite)
    super.tearDown()
  }

  // MARK: Video playback in Recents

  func testAVideosSpeedAndSectionAreStoredWithItsRecentsItem() throws {
    var snap = Snap(pixelWidth: 10, pixelHeight: 10)
    snap.videoExtension = "mp4"
    snap.videoOptions = FloatingVideoOptions(speed: 1.5, section: 30...45)
    let decoded = try JSONDecoder().decode(Snap.self, from: JSONEncoder().encode(snap))
    XCTAssertEqual(decoded.videoOptions, FloatingVideoOptions(speed: 1.5, section: 30...45))
  }

  func testOlderRecentsItemsPlayAtNormalSpeed() throws {
    let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","createdAt":0,"pixelWidth":1,"pixelHeight":1,"origin":"imported","barcodes":[],"videoExtension":"mov"}"#
    let snap = try JSONDecoder().decode(Snap.self, from: Data(old.utf8))
    XCTAssertEqual(snap.videoOptions, FloatingVideoOptions())
  }

  func testUnknownSpeedsAndBackwardSectionsAreIgnored() {
    var snap = Snap(pixelWidth: 1, pixelHeight: 1)
    snap.videoSpeed = 7
    snap.videoSectionStart = 20
    snap.videoSectionEnd = 10
    XCTAssertEqual(snap.videoOptions, FloatingVideoOptions())
  }

  func testNormalPlaybackStoresNothing() {
    var snap = Snap(pixelWidth: 1, pixelHeight: 1)
    snap.videoOptions = FloatingVideoOptions()
    XCTAssertNil(snap.videoSpeed)
    XCTAssertNil(snap.videoSectionStart)
  }

  // MARK: Web links in Recents

  func testOpeningALinkAgainMovesItToTheTopAndKeepsItsTitleAndStar() throws {
    let links = RecentLinks(defaults: defaults)
    let first = try XCTUnwrap(URL(string: "https://example.com/a"))
    let second = try XCTUnwrap(URL(string: "https://example.com/b"))
    links.record(first)
    links.setTitle("  Practice video  ", for: first)
    links.toggleStar(try XCTUnwrap(links.items.first?.id))
    links.record(second)
    links.record(first)
    XCTAssertEqual(links.items.map(\.url), [first, second])
    XCTAssertEqual(links.items[0].title, "Practice video")
    XCTAssertTrue(links.items[0].isStarred)
    XCTAssertEqual(RecentLinks(defaults: defaults).items.map(\.url), [first, second], "Saved across launches")
  }

  func testLinkHistoryIsCappedButKeepsStarredLinks() throws {
    let links = RecentLinks(defaults: defaults)
    let starred = try XCTUnwrap(URL(string: "https://example.com/starred"))
    links.record(starred)
    links.toggleStar(try XCTUnwrap(links.items.first?.id))
    for index in 0..<(RecentLinks.limit + 5) {
      links.record(try XCTUnwrap(URL(string: "https://example.com/\(index)")))
    }
    XCTAssertEqual(links.items.filter { !$0.isStarred }.count, RecentLinks.limit)
    XCTAssertTrue(links.items.contains { $0.url == starred })
    links.clearUnstarred()
    XCTAssertEqual(links.items.map(\.url), [starred])
  }

  func testOnlyWebLinksAreKept() throws {
    let links = RecentLinks(defaults: defaults)
    links.record(try XCTUnwrap(URL(string: "file:///tmp/a.mp4")))
    XCTAssertTrue(links.items.isEmpty)
  }

  func testALinkWithoutATitleShowsItsSite() throws {
    let link = RecentLink(url: try XCTUnwrap(URL(string: "https://www.youtube.com/watch?v=1")), title: "")
    XCTAssertEqual(link.displayTitle, "youtube.com")
    XCTAssertTrue(RecentEntry.link(link).matches("youtube"))
  }

  // MARK: Shortcuts actions

  func testATimerShortcutUsesTheChosenLength() {
    let config = ToolIntentSetup.timer(minutes: 2, seconds: 30, alarm: false)
    XCTAssertEqual(config.kind, .countdown)
    XCTAssertEqual(config.duration, 150)
    XCTAssertFalse(config.alarmWhenFinished)
    XCTAssertNoThrow(try config.validate())
  }

  func testAZeroLengthTimerIsRejected() {
    XCTAssertThrowsError(try ToolIntentSetup.timer(minutes: 0, seconds: 0, alarm: false).validate())
  }

  func testEveryToolChoiceFloatsADifferentTool() {
    let kinds = FloatToolChoice.allCases.map(\.kind)
    XCTAssertEqual(Set(kinds).count, kinds.count)
    XCTAssertFalse(kinds.contains(.countdown), "Timers have their own action with a length")
  }

  func testShortcutFileCopiesAreRemovedAndNothingElseIs() throws {
    let outside = FileManager.default.temporaryDirectory.appendingPathComponent("Build37-\(UUID().uuidString).txt")
    try "keep".write(to: outside, atomically: true, encoding: .utf8)
    defer { try? FileManager.default.removeItem(at: outside) }
    IntentFileCopy.remove(outside)
    XCTAssertTrue(FileManager.default.fileExists(atPath: outside.path))

    let folder = IntentFileCopy.folder.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let copy = folder.appendingPathComponent("clip.mp4")
    try Data([1]).write(to: copy)
    IntentFileCopy.remove(copy)
    XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
  }

  // MARK: Document text for the teleprompter

  func testPageTextBecomesParagraphs() {
    let script = PDFReference.script(fromPages: ["First line\nof a paragraph.\n\nSecond paragraph.", "", "Page two."])
    XCTAssertEqual(script, "First line of a paragraph.\n\nSecond paragraph.\n\nPage two.")
  }

  func testScriptsAreLimitedToTheTeleprompterLength() {
    let script = PDFReference.script(fromPages: [String(repeating: "word ", count: 10_000)])
    XCTAssertLessThanOrEqual(script.count, 20_000)
  }

  func testAWordDocumentsTextBecomesAScript() async throws {
    let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "Sample", withExtension: "docx", subdirectory: "Fixtures"))
    let pdf = try await DocumentImport.pdf(from: url)
    let script = try await pdf.readScript().text
    XCTAssertTrue(script.contains("Cod document import check."))
    XCTAssertTrue(script.contains("Paragraph 120"))
    var config = FloatingToolConfiguration(kind: .teleprompter)
    config.text = script
    XCTAssertNoThrow(try config.validate())
  }
}
