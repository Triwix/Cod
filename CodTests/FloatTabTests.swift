import AVFoundation
import XCTest
@testable import Cod

/// The Float tab's tiles, pictures and photo switch.
@MainActor
final class FloatTabTests: XCTestCase {
  private var defaults: UserDefaults!
  private let suite = "FloatTabTests"

  override func setUp() async throws {
    defaults = UserDefaults(suiteName: suite)
    defaults.removePersistentDomain(forName: suite)
  }
  override func tearDown() async throws { defaults.removePersistentDomain(forName: suite) }

  private func setup(_ kind: FloatingToolKind, _ recents: RecentFloats, now: Date = Date()) -> FloatingToolConfiguration {
    ToolSetup.current(kind, recents: recents, defaults: defaults, now: now)
  }

  // MARK: Tool setups

  func testANewToolShowsItsDefaults() {
    let recents = RecentFloats(defaults: defaults)
    XCTAssertEqual(setup(.countdown, recents).duration, 300)
    XCTAssertEqual(setup(.pomodoro, recents).focusDuration, 25 * 60)
    XCTAssertFalse(setup(.stopwatch, recents).showsHundredths)
  }

  func testATileRemembersHowItsToolLastFloated() {
    let recents = RecentFloats(defaults: defaults)
    var pomodoro = FloatingToolConfiguration(kind: .pomodoro)
    pomodoro.focusDuration = 50 * 60
    pomodoro.palette = .yellow
    recents.record(pomodoro)
    recents.record(FloatingToolConfiguration(kind: .stopwatch))
    XCTAssertEqual(setup(.pomodoro, recents).focusDuration, 50 * 60)
    XCTAssertEqual(setup(.pomodoro, recents).palette, .yellow)
    XCTAssertEqual(setup(.countdown, recents).palette, .system, "Other tools keep their own look")
  }

  func testSettingsChangedInTheEditorWinOverTheLastFloat() {
    let recents = RecentFloats(defaults: defaults)
    var timer = FloatingToolConfiguration(kind: .countdown)
    timer.duration = 600
    recents.record(timer)
    defaults.set(90, forKey: "cod.tools.timerDuration")
    defaults.set(false, forKey: "cod.tools.keepTimerRunningOnClose")
    XCTAssertEqual(setup(.countdown, recents).duration, 90)
    XCTAssertFalse(setup(.countdown, recents).keepTimerRunningOnClose)
    defaults.set(false, forKey: "cod.tools.clockDate")
    defaults.set(120.0, forKey: "cod.tools.clockTimeSize")
    XCTAssertFalse(setup(.clock, recents).showsClockDate)
    XCTAssertEqual(setup(.clock, recents).clockTimeSize, 120)
  }

  func testAFinishedEventIsForgotten() {
    let recents = RecentFloats(defaults: defaults)
    let now = Date()
    var event = FloatingToolConfiguration(kind: .event)
    event.eventTitle = "Launch"
    event.eventDate = now.addingTimeInterval(3_600)
    recents.record(event)
    XCTAssertEqual(setup(.event, recents, now: now).eventTitle, "Launch")
    let later = now.addingTimeInterval(7_200)
    let over = setup(.event, recents, now: later)
    XCTAssertEqual(over.eventTitle, "")
    XCTAssertGreaterThan(over.eventDate, later)
  }

  func testTheTextTileUsesTheUnfinishedDraft() {
    XCTAssertTrue(ToolSetup.textDraft(defaults: defaults).configuration.text.isEmpty)
    defaults.set("Gate 7", forKey: "cod.tools.referenceDraft")
    defaults.set(true, forKey: "cod.tools.referencePrompter")
    defaults.set(5, forKey: "cod.tools.prompterDelay")
    let draft = ToolSetup.textDraft(defaults: defaults)
    XCTAssertEqual(draft.configuration.text, "Gate 7")
    XCTAssertTrue(draft.teleprompterEnabled)
    XCTAssertEqual(draft.configuration.prompterCountdownSeconds, 5)
  }

  // MARK: See all

  func testSeeAllShowsPicturesOnlyWithEnoughToFillIt() {
    XCTAssertNil(RollMosaic.columns(for: 3))
    XCTAssertEqual(RollMosaic.columns(for: 4), 2)
    XCTAssertEqual(RollMosaic.columns(for: 8), 2)
    XCTAssertEqual(RollMosaic.columns(for: 9), 3)
  }

  // MARK: Image sets

  func testASetTakesTheProportionsMostOfItsPicturesShare() throws {
    XCTAssertEqual(try XCTUnwrap(Slideshow.bestRatio([0.75, 4 / 3, 4 / 3])), 4 / 3, accuracy: 0.001)
    XCTAssertEqual(try XCTUnwrap(Slideshow.bestRatio([0.75, 4 / 3])), 0.75, accuracy: 0.001, "The first wins a tie")
    XCTAssertNil(Slideshow.bestRatio([]))
    for ratio in [0.1, 0.46, 0.75, 1, 1.78, 9] {
      let canvas = Slideshow.canvas(ratio: ratio)
      XCTAssertEqual(canvas.width.truncatingRemainder(dividingBy: 2), 0); XCTAssertEqual(canvas.height.truncatingRemainder(dividingBy: 2), 0)
      XCTAssertEqual(canvas.width / canvas.height, min(2.4, max(1 / 2.4, ratio)), accuracy: 0.02)
    }
  }

  func testASetShowsWholePicturesUntilAnotherShapeCropsThem() throws {
    // Red above blue: a crop to a wide window loses the top and bottom edges.
    let picture = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 400)).image { context in
      UIColor.green.setFill(); context.fill(CGRect(x: 0, y: 0, width: 300, height: 400))
      UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 300, height: 40))
    }
    let staged = try Slideshow.Staged()
    try staged.add(picture); try staged.add(picture)
    var set = FloatingToolConfiguration(kind: .slideshow)
    set.slideRatio = Slideshow.bestRatio(staged.ratios)
    set.slideNames = try staged.publish()
    defer { for name in set.slideNames { try? FileManager.default.removeItem(at: Slideshow.directory.appendingPathComponent(name)) } }
    XCTAssertEqual(set.windowShapes.first, .original)
    func topAndSide(_ configuration: FloatingToolConfiguration) throws -> (top: [UInt8], side: [UInt8], size: CGSize) {
      let frame = FloatingToolRenderer.render(configuration: configuration, elapsed: 0, date: .now)
      return (try color(of: frame, x: 0.5, y: 0.02), try color(of: frame, x: 0.02, y: 0.4), frame.size)
    }
    set.palette = .yellow
    set.windowShape = .original
    let whole = try topAndSide(set)
    XCTAssertEqual(whole.size.width / whole.size.height, 0.75, accuracy: 0.01)
    XCTAssertGreaterThan(whole.top[0], 200); XCTAssertLessThan(whole.top[1], 80)
    set.windowShape = .wide
    let cropped = try topAndSide(set)
    XCTAssertGreaterThan(cropped.top[1], 200, "The red edge is cropped away")
    XCTAssertLessThan(cropped.side[0], 80, "No bars beside the picture")
    // PDF pages and sets from earlier versions stay whole.
    set.slideRatio = nil
    let page = try topAndSide(set)
    XCTAssertGreaterThan(page.top[0], 200); XCTAssertLessThan(page.top[1], 80)
    XCTAssertFalse(set.windowShapes.contains(.original))
    XCTAssertGreaterThan(page.side[0], 80, "The background shows beside it")
  }

  private func color(of image: UIImage, x: Double, y: Double) throws -> [UInt8] {
    let source = try XCTUnwrap(image.cgImage)
    var pixel = [UInt8](repeating: 0, count: 4)
    let context = try XCTUnwrap(CGContext(
      data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
    let point = CGRect(x: Double(source.width) * x, y: Double(source.height) * y, width: 1, height: 1)
    context.draw(try XCTUnwrap(source.cropping(to: point.integral)), in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return pixel
  }

  // MARK: Pictures

  func testTheNewestItemsAreShownWithoutScreenshots() {
    let library = ["photo 1", "shot 1", "video 1", "shot 2", "photo 2", "photo 3"]
    var read = 0
    let newest = HomePhotos.newest(3, of: library.count) { index -> String? in
      read += 1
      return library[index].hasPrefix("shot") ? nil : library[index]
    }
    XCTAssertEqual(newest, ["photo 1", "video 1", "photo 2"])
    XCTAssertEqual(read, 5, "Stops reading the library after the third")
    XCTAssertEqual(HomePhotos.newest(3, of: 1) { _ in "photo" }, ["photo"])
    XCTAssertTrue(HomePhotos.newest(3, of: 0) { _ in "photo" }.isEmpty)
  }

  func testSwitchedOffNothingOfTheirsIsKept() {
    let photos = HomePhotos()
    photos.refresh(enabled: false)
    XCTAssertFalse(photos.isShowingOwn)
    XCTAssertNil(photos.screenshot); XCTAssertTrue(photos.recent.isEmpty)
  }

  func testThePhotoSwitchIsOnUntilTurnedOffAndIsRemembered() {
    let settings = AppSettings(defaults: defaults)
    XCTAssertTrue(settings.showsOwnPhotos)
    settings.showsOwnPhotos = false
    XCTAssertFalse(AppSettings(defaults: defaults).showsOwnPhotos)
  }

  func testExamplePicturesAndAClipWithoutSoundAreBundled() async throws {
    for name in ["ExampleScreenshot", "ExampleLake", "ExampleDunes", "ExampleKoi"] {
      XCTAssertNotNil(UIImage(named: name), name)
    }
    guard case .file(let url)? = LoopingClip.Source.example else { return XCTFail("No example clip") }
    let asset = AVURLAsset(url: url)
    let sound = try await asset.loadTracks(withMediaType: .audio)
    let picture = try await asset.loadTracks(withMediaType: .video)
    XCTAssertTrue(sound.isEmpty)
    XCTAssertEqual(picture.count, 1)
  }
}
