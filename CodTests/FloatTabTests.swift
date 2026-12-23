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

  func testAFinishedEventIsForgottenAndANewOneIsAskedFor() {
    let recents = RecentFloats(defaults: defaults)
    let now = Date()
    XCTAssertFalse(ToolSetup.isReadyToFloat(setup(.event, recents, now: now), recents: recents, canReadSpeed: true, now: now),
                   "A made-up date isn't worth floating")
    var event = FloatingToolConfiguration(kind: .event)
    event.eventTitle = "Launch"
    event.eventDate = now.addingTimeInterval(3_600)
    recents.record(event)
    let upcoming = setup(.event, recents, now: now)
    XCTAssertEqual(upcoming.eventTitle, "Launch")
    XCTAssertTrue(ToolSetup.isReadyToFloat(upcoming, recents: recents, canReadSpeed: true, now: now))
    let later = now.addingTimeInterval(7_200)
    let over = setup(.event, recents, now: later)
    XCTAssertEqual(over.eventTitle, "")
    XCTAssertGreaterThan(over.eventDate, later)
    XCTAssertFalse(ToolSetup.isReadyToFloat(over, recents: recents, canReadSpeed: true, now: later))
  }

  func testToolsThatNeedAnAnswerFirstDoNotFloatFromTheirTile() {
    let recents = RecentFloats(defaults: defaults)
    defaults.set(0, forKey: "cod.tools.timerDuration")
    XCTAssertFalse(ToolSetup.isReadyToFloat(setup(.countdown, recents), recents: recents, canReadSpeed: true))
    XCTAssertFalse(ToolSetup.isReadyToFloat(setup(.speedometer, recents), recents: recents, canReadSpeed: false))
    XCTAssertTrue(ToolSetup.isReadyToFloat(setup(.speedometer, recents), recents: recents, canReadSpeed: true))
    for kind in [FloatingToolKind.stopwatch, .clock, .pomodoro, .worldClock, .system] {
      XCTAssertTrue(ToolSetup.isReadyToFloat(setup(kind, recents), recents: recents, canReadSpeed: false), kind.title)
    }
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

  // MARK: Pictures

  func testTheNewestVideoLeadsWithTheNewestPhotosBesideIt() {
    let both = HomePhotos.arrange(photos: ["p1", "p2", "p3"], videos: ["v1", "v2"])
    XCTAssertEqual(both.main, "v1"); XCTAssertEqual(both.others, ["p1", "p2"])
    let photosOnly = HomePhotos.arrange(photos: ["p1", "p2", "p3"], videos: [])
    XCTAssertEqual(photosOnly.main, "p1"); XCTAssertEqual(photosOnly.others, ["p2", "p3"])
    let videosOnly = HomePhotos.arrange(photos: [], videos: ["v1", "v2", "v3"])
    XCTAssertEqual(videosOnly.main, "v1"); XCTAssertEqual(videosOnly.others, ["v2", "v3"])
    XCTAssertNil(HomePhotos.arrange(photos: [String](), videos: []).main)
  }

  func testSwitchedOffNothingOfTheirsIsKept() {
    let photos = HomePhotos()
    photos.refresh(enabled: false)
    XCTAssertFalse(photos.isShowingOwn)
    XCTAssertNil(photos.screenshot); XCTAssertNil(photos.main); XCTAssertTrue(photos.others.isEmpty)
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
