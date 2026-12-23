import CoreLocation
import UniformTypeIdentifiers
import XCTest
@testable import Cod

/// The build 37 audit's findings: damaged saves, clearing Recents, late
/// requests, what needs Pro, timers, location, documents and shared links.
@MainActor
final class Build38Tests: XCTestCase {
  private var suite: String!
  private var defaults: UserDefaults!
  private var directory: URL!

  override func setUp() {
    super.setUp()
    suite = "Build38-\(UUID().uuidString)"
    defaults = UserDefaults(suiteName: suite)
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDown() {
    defaults.removePersistentDomain(forName: suite)
    try? FileManager.default.removeItem(at: directory)
    super.tearDown()
  }

  private let recentToolsKey = "cod.home.recentFloats"
  private let wideRed = UIColor(displayP3Red: 1, green: 0, blue: 0, alpha: 1)

  private func picture(_ color: UIColor = .red, size: CGSize = .init(width: 40, height: 30)) -> UIImage {
    let format = UIGraphicsImageRendererFormat.default()
    format.scale = 1
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      color.setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }
  }

  private func coordinator(isPro: Bool = false, pip: PiPPinController? = nil) -> CaptureCoordinator {
    if isPro { defaults.set("lifetime", forKey: "cod.pro.lastAccess") }
    return CaptureCoordinator(
      store: SnapStore(baseDirectory: directory), settings: AppSettings(defaults: defaults),
      pip: pip ?? PiPPinController(isSupported: false), pro: ProStore(defaults: defaults),
      quickHandoff: QuickFloatHandoff(container: { [directory] in directory }),
      linkHandoff: SharedLinkHandoff(container: { [directory] in directory }))
  }

  private func wait(_ seconds: TimeInterval = 10, until condition: () -> Bool) async throws {
    let end = Date().addingTimeInterval(seconds)
    while !condition(), Date() < end { try await Task.sleep(for: .milliseconds(20)) }
  }

  // MARK: D2: colors and damaged rows

  func testWideGamutColorsSurviveSaving() throws {
    let colors = FloatingColors(background: wideRed, foreground: .white)
    let decoded = try JSONDecoder().decode(FloatingColors.self, from: JSONEncoder().encode(colors))
    var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
    XCTAssertTrue(decoded.background.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
    XCTAssertGreaterThan(red, 1.05, "Still the wide red, not a clipped one")
    XCTAssertLessThan(green, 0)
  }

  func testColorsBuild37WroteButCouldNotReadDecode() throws {
    let saved = #"{"background":[1.09309,-0.22684,-0.15008,1],"foreground":[1,1,1,1]}"#
    XCTAssertNoThrow(try JSONDecoder().decode(FloatingColors.self, from: Data(saved.utf8)))
    let damaged = #"{"background":[90,0,0,1],"foreground":[1,1,1,1]}"#
    XCTAssertThrowsError(try JSONDecoder().decode(FloatingColors.self, from: Data(damaged.utf8)))
  }

  func testACardWithAWideGamutColorDoesNotHideTheOthers() throws {
    let store = SavedReferenceStore(directory: directory)
    try store.save(.init(name: "Plain", detail: "Text", text: .init(text: "One")))
    try store.save(.init(
      name: "Bright", detail: "Text",
      text: .init(text: "Two", colors: .init(background: wideRed, foreground: .white))))
    let reopened = SavedReferenceStore(directory: directory)
    XCTAssertNil(reopened.loadError)
    XCTAssertEqual(Set(reopened.items.map(\.name)), ["Plain", "Bright"])
  }

  func testOneDamagedToolKeepsTheRestAndIsWrittenBack() throws {
    let recents = RecentFloats(defaults: defaults)
    recents.record(.init(kind: .stopwatch))
    recents.toggleStar(try XCTUnwrap(recents.items.first?.id))
    var rows = try XCTUnwrap(
      JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: recentToolsKey))) as? [Any])
    rows.append(["future": "row"])
    defaults.set(try JSONSerialization.data(withJSONObject: rows), forKey: recentToolsKey)

    let reopened = RecentFloats(defaults: defaults)
    XCTAssertEqual(reopened.items.count, 1)
    XCTAssertTrue(reopened.items[0].isStarred)
    XCTAssertFalse(reopened.isComplete)
    reopened.record(.init(kind: .clock))
    let written = try XCTUnwrap(
      JSONSerialization.jsonObject(with: XCTUnwrap(defaults.data(forKey: recentToolsKey))) as? [[String: Any]])
    XCTAssertTrue(written.contains { $0["future"] as? String == "row" }, "The unreadable row is kept")
    XCTAssertEqual(RecentFloats(defaults: defaults).items.count, 2)
  }

  func testAnUnreadableListIsSetAsideBeforeItIsReplaced() {
    let bytes = Data("not a list".utf8)
    defaults.set(bytes, forKey: recentToolsKey)
    let recents = RecentFloats(defaults: defaults)
    XCTAssertFalse(recents.isComplete)
    recents.record(.init(kind: .stopwatch))
    XCTAssertEqual(defaults.data(forKey: recentToolsKey + ".unreadable"), bytes)
  }

  // MARK: D3: image cleanup

  func testNoImagesAreCleanedUpUnlessEveryListWasRead() throws {
    let names = try Slideshow.store([picture(), picture(.blue)])
    defer { names.forEach { try? FileManager.default.removeItem(at: Slideshow.directory.appendingPathComponent($0)) } }
    let exists = { FileManager.default.fileExists(atPath: Slideshow.directory.appendingPathComponent(names[0]).path) }
    let references = SavedReferenceStore(directory: directory)
    let good = RecentFloats(defaults: defaults)

    Slideshow.removeUnusedAtLaunch(references: references, recents: good, protectedDataAvailable: false)
    XCTAssertTrue(exists(), "Before the first unlock the lists look empty")

    defaults.set(Data("damaged".utf8), forKey: recentToolsKey)
    Slideshow.removeUnusedAtLaunch(
      references: references, recents: RecentFloats(defaults: defaults), protectedDataAvailable: true)
    XCTAssertTrue(exists(), "A damaged Recents list")

    let broken = directory.appendingPathComponent("broken")
    try FileManager.default.createDirectory(at: broken, withIntermediateDirectories: true)
    try Data("damaged".utf8).write(to: broken.appendingPathComponent("index.json"))
    Slideshow.removeUnusedAtLaunch(
      references: SavedReferenceStore(directory: broken), recents: good, protectedDataAvailable: true)
    XCTAssertTrue(exists(), "A damaged saved-card file")

    XCTAssertNil(Slideshow.namesInUse(references: references, recents: good, protectedDataAvailable: true),
                 "Still off while the damaged list is set aside")
    defaults.removeObject(forKey: recentToolsKey + ".unreadable")
    var set = FloatingToolConfiguration(kind: .slideshow)
    set.slideNames = names
    good.record(set)
    XCTAssertEqual(Slideshow.namesInUse(references: references, recents: good, protectedDataAvailable: true), Set(names))
  }

  // MARK: D1: clearing and History Off

  private func filledCleaner() throws -> (RecentsCleaner, script: FloatingToolConfiguration, slides: [String]) {
    let snaps = SnapStore(baseDirectory: directory)
    snaps.add(image: picture(), origin: .imported, limit: .unlimited)
    let tools = RecentFloats(defaults: defaults), links = RecentLinks(defaults: defaults, isHistoryOff: { false })
    let references = SavedReferenceStore(directory: directory.appendingPathComponent("Cards"))
    var script = FloatingToolConfiguration(kind: .teleprompter)
    script.text = "Private script"
    tools.record(script)
    var set = FloatingToolConfiguration(kind: .slideshow)
    set.slideNames = try Slideshow.store([picture(), picture(.blue)])
    tools.record(set)
    links.record(try XCTUnwrap(URL(string: "https://example.com/private")))
    try references.save(.init(name: "Card", detail: "Text", text: .init(text: "Kept")))
    return (RecentsCleaner(snaps: snaps, references: references, tools: tools, links: links, defaults: defaults),
            script, set.slideNames)
  }

  func testClearRecentsRemovesEveryKindButKeepsStarsAndCards() throws {
    let (cleaner, script, slides) = try filledCleaner()
    let id = try XCTUnwrap(cleaner.tools.items.first { $0.configuration.kind == .teleprompter }?.id)
    cleaner.tools.toggleStar(id)
    cleaner.clearRecents()
    XCTAssertTrue(cleaner.snaps.snaps.isEmpty)
    XCTAssertTrue(cleaner.links.items.isEmpty)
    XCTAssertEqual(cleaner.tools.items.map(\.configuration.text), [script.text])
    XCTAssertEqual(cleaner.references.items.count, 1)
    XCTAssertFalse(FileManager.default.fileExists(atPath: Slideshow.directory.appendingPathComponent(slides[0]).path))
  }

  func testDeleteEverythingRemovesTheUnsavedEditAndImagesButNotTheDraftOrFloatingSet() throws {
    let (cleaner, _, slides) = try filledCleaner()
    defer { slides.forEach { try? FileManager.default.removeItem(at: Slideshow.directory.appendingPathComponent($0)) } }
    let floating = try XCTUnwrap(cleaner.tools.items.first { $0.configuration.kind == .slideshow }?.configuration)
    defaults.set("Edited import", forKey: FloatingTextView.unsavedEditKey)
    defaults.set("My draft", forKey: "cod.tools.referenceDraft")
    XCTAssertTrue(cleaner.hasAnything)
    try cleaner.deleteEverything(inUse: floating)
    XCTAssertFalse(cleaner.hasAnything)
    XCTAssertNil(defaults.string(forKey: FloatingTextView.unsavedEditKey))
    XCTAssertEqual(defaults.string(forKey: "cod.tools.referenceDraft"), "My draft")
    XCTAssertTrue(FileManager.default.fileExists(atPath: Slideshow.directory.appendingPathComponent(slides[0]).path),
                  "The set on screen keeps its images")
  }

  func testOnlyWebLinksLeftStillCountsAsSomethingToClear() throws {
    let links = RecentLinks(defaults: defaults, isHistoryOff: { false })
    let cleaner = RecentsCleaner(
      snaps: SnapStore(baseDirectory: directory), references: SavedReferenceStore(directory: directory.appendingPathComponent("Cards")),
      tools: RecentFloats(defaults: defaults), links: links, defaults: defaults)
    XCTAssertFalse(cleaner.hasAnything)
    links.record(try XCTUnwrap(URL(string: "https://example.com")))
    XCTAssertTrue(cleaner.hasAnything)
  }

  func testHistoryOffKeepsOnlyStarredLinks() throws {
    var isOff = false
    let links = RecentLinks(defaults: defaults, isHistoryOff: { isOff })
    let starred = try XCTUnwrap(URL(string: "https://example.com/starred"))
    links.record(starred)
    links.toggleStar(links.items[0].id)
    links.record(try XCTUnwrap(URL(string: "https://example.com/other")))
    isOff = true
    links.record(try XCTUnwrap(URL(string: "https://example.com/new")))
    XCTAssertEqual(links.items.count, 2, "Nothing new is recorded")
    XCTAssertEqual(RecentLinks(defaults: defaults, isHistoryOff: { true }).items.map(\.url), [starred],
                   "Links saved by earlier builds with History Off are removed")
  }

  // MARK: D4 and U1: scripts and drafts

  func testARecentScriptOpensWithItsOwnTextAndSettings() {
    var configuration = FloatingToolConfiguration(kind: .teleprompter)
    configuration.text = "Original script"
    configuration.scrollSpeed = 57
    configuration.windowShape = .tall
    let draft = TextReferenceDraft(text: "", saved: nil, teleprompter: true, recent: configuration)
    XCTAssertTrue(draft.teleprompterEnabled)
    XCTAssertEqual(draft.configuration.text, "Original script")
    XCTAssertEqual(draft.configuration.scrollSpeed, 57)
    XCTAssertEqual(draft.configuration.windowShape, .tall)
  }

  // MARK: E1 and E2: late requests

  func testAFileFromAShortcutOpens() async throws {
    // The unit test host runs the real app, so this goes through RootView.
    let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let root = try XCTUnwrap(scene.windows.compactMap(\.rootViewController).first)
    try await wait { root.view.window != nil && scene.activationState == .foregroundActive }
    let pdf = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 100, height: 100)).pdfData { $0.beginPage() }
    let file = try IntentFileCopy.store(
      source: nil, data: pdf, name: "Test.pdf", maximumBytes: 1_000_000, tooLarge: DocumentImport.ImportError.tooLarge)
    IntentInbox.shared.deliverReference(.file(file, autoFloat: false))
    try await wait { root.presentedViewController != nil }
    let opened = root.presentedViewController
    XCTAssertNotNil(opened, "The document's screen opens")
    XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "Cod's copy is removed afterwards")
    opened?.dismiss(animated: false)
    try await wait { root.presentedViewController == nil }
  }

  private func archivedVideo(in store: SnapStore) async throws -> (Snap, VideoReference) {
    let clip = try await FloatingClip.make(from: picture(size: .init(width: 80, height: 40)))
    let reference = try await VideoReference.copy(from: clip)
    let added = try await store.add(video: reference, limit: .unlimited)
    return (try XCTUnwrap(added), reference)
  }

  func testALateVideoReplayDoesNotReplaceNewerWork() async throws {
    let coordinator = coordinator(isPro: true)
    let (snap, _) = try await archivedVideo(in: coordinator.store)
    coordinator.reopenVideo(snap)
    coordinator.prioritizeExplicitInput()
    coordinator.route = .init(kind: .text("Newer"))
    try await Task.sleep(for: .seconds(1.5))
    guard case .text("Newer", _, _)? = coordinator.route?.kind else { return XCTFail("The video replaced the text") }
    coordinator.route = nil
    coordinator.reopenVideo(snap)
    try await wait { coordinator.route != nil }
    guard case .video? = coordinator.route?.kind else { return XCTFail("An uninterrupted replay still opens") }
  }

  func testCropTakingOverFromAStartingFloatEndsItsLoadingState() async throws {
    let coordinator = coordinator(pip: PiPPinController(isSupported: true))
    coordinator.floatImmediately(image: picture())
    try await wait { coordinator.pip.status == .preparing }
    XCTAssertTrue(coordinator.isWorking)
    coordinator.restoreFloatingSelection(picture(.blue))
    XCTAssertFalse(coordinator.isWorking)
    try await Task.sleep(for: .milliseconds(500))
    XCTAssertFalse(coordinator.isWorking)
    XCTAssertNotNil(coordinator.pending)
    coordinator.pip.stop()
  }

  // MARK: P1: PDF pages

  func testFloatingACropOfAPDFPageNeedsPro() async throws {
    let coordinator = coordinator()
    coordinator.restoreFloatingSelection(picture(), origin: .imported, requires: .pdf)
    XCTAssertEqual(coordinator.pending?.requires, .pdf)
    coordinator.run(.float, image: picture(), rect: CGRect(x: 0, y: 0, width: 40, height: 30), origin: .imported, requires: .pdf)
    try await wait { coordinator.proPrompt != nil }
    XCTAssertEqual(coordinator.proPrompt?.feature, .pdf)
    XCTAssertNotNil(coordinator.pending, "The crop is still there after the Pro screen")
    XCTAssertTrue(coordinator.store.snaps.isEmpty, "Nothing reached image history")
    XCTAssertFalse(coordinator.isWorking)
  }

  func testCopyingAPDFCropIsFreeAndItsRecentsItemStillNeedsProToFloat() async throws {
    let coordinator = coordinator()
    coordinator.run(.copyImage, image: picture(), rect: CGRect(x: 0, y: 0, width: 40, height: 30), origin: .imported, requires: .pdf)
    try await wait { !coordinator.store.snaps.isEmpty }
    XCTAssertNil(coordinator.proPrompt)
    let snap = try XCTUnwrap(coordinator.store.snaps.first)
    XCTAssertEqual(snap.requiredFeature, .pdf)
    // The list is written in the background.
    try await wait { !SnapStore(baseDirectory: directory).snaps.isEmpty }
    let relaunched = try XCTUnwrap(SnapStore(baseDirectory: directory).snaps.first)
    XCTAssertEqual(relaunched.requiredFeature, .pdf)
    coordinator.floatSnap(relaunched)
    XCTAssertEqual(coordinator.proPrompt?.feature, .pdf)
  }

  func testOrdinaryImagesAndProPDFCropsFloatWithoutAPrompt() async throws {
    let free = coordinator()
    free.run(.float, image: picture(), rect: CGRect(x: 0, y: 0, width: 40, height: 30), origin: .imported)
    try await wait { !free.store.snaps.isEmpty }
    XCTAssertNil(free.proPrompt)
    let pro = coordinator(isPro: true)
    let before = pro.store.snaps.count
    pro.run(.float, image: picture(.blue), rect: CGRect(x: 0, y: 0, width: 40, height: 30), origin: .imported, requires: .pdf)
    try await wait { pro.store.snaps.count > before }
    XCTAssertNil(pro.proPrompt)
    XCTAssertGreaterThan(pro.store.snaps.count, before)
  }

  // MARK: P2–P4: what the Pro screen says

  func testVideoBenefitSeparatesLinksFromEditingYourOwnVideos() throws {
    let detail = ProFeature.video.detail
    let editing = try XCTUnwrap(detail.range(of: "crop"))
    let links = try XCTUnwrap(detail.range(of: "Web links"))
    XCTAssertTrue(detail[..<editing.lowerBound].contains("Your videos"))
    XCTAssertFalse(detail[links.lowerBound...].contains("speed"))
  }

  func testEachPlanShowsOnlyItsOwnTrial() {
    let week = TrialLength(value: 1, unit: .week)
    XCTAssertEqual(ProCopy.buyTitle(.yearly, trial: week), "Start 7-Day Free Trial")
    XCTAssertEqual(ProCopy.buyTitle(.monthly, trial: nil), "Subscribe")
    XCTAssertEqual(ProCopy.buyTitle(.lifetime, trial: nil), "Buy Lifetime")
    let trial = ProCopy.disclosure(.yearly, price: "$11.99", trial: week)
    XCTAssertTrue(trial.hasPrefix("Free for 7 days, then $11.99 a year."), trial)
    XCTAssertTrue(trial.contains("at least 24 hours before the trial ends"), trial)
    XCTAssertFalse(trial.contains("won't be charged"), trial)
    XCTAssertFalse(ProCopy.disclosure(.monthly, price: "$1.99", trial: nil).contains("Free"))
  }

  func testLifetimeOwnersCanStillSeeTheirSubscription() {
    let end = Date(timeIntervalSinceNow: 86_400 * 20)
    let yearly = ProEntitlement(plan: .yearly, expiresAt: end, willRenew: true)
    for entitlements in [[yearly, .init(plan: .lifetime)], [.init(plan: .lifetime), yearly]] {
      XCTAssertEqual(ProAccess.resolve(entitlements), .lifetime)
      XCTAssertEqual(ProAccess.subscription(in: entitlements), yearly)
    }
    XCTAssertNil(ProAccess.subscription(in: [.init(plan: .lifetime)]))
    XCTAssertNil(ProAccess.subscription(in: [.init(plan: .yearly, expiresAt: end, isRevoked: true)]))
    XCTAssertTrue(ProStore.renewalNote(for: yearly)?.contains("still renews") ?? false)
    var cancelled = yearly
    cancelled.willRenew = false
    XCTAssertNil(ProStore.renewalNote(for: cancelled), "It won't charge again")
    var unknown = yearly
    unknown.willRenew = nil
    XCTAssertFalse(ProStore.renewalNote(for: unknown)?.contains("still renews") ?? true)
  }

  // MARK: L1: location and readings

  func testPreviewingTheSpeedometerNeverUsesBackgroundLocation() {
    let location = FakeLocation()
    var storageReads = 0
    let sampler = SystemMetricsSampler(makeLocation: { location }, readFreeStorage: { storageReads += 1; return 1 })
    let speedometer = FloatingToolConfiguration(kind: .speedometer)

    let preview = sampler.begin(.init(speedometer, isFloating: false))
    XCTAssertEqual(location.starts, 1)
    XCTAssertFalse(location.allowsBackgroundLocationUpdates)
    let floating = sampler.begin(.init(speedometer, isFloating: true))
    XCTAssertTrue(location.allowsBackgroundLocationUpdates)
    XCTAssertEqual(location.starts, 1, "Both share one request")
    sampler.end(floating)
    XCTAssertFalse(location.allowsBackgroundLocationUpdates, "Closing the window ends background updates")
    XCTAssertEqual(location.stops, 0, "The preview is still open")
    sampler.end(preview)
    sampler.end(preview)
    XCTAssertEqual(location.stops, 1)
    XCTAssertEqual(storageReads, 0, "The speedometer doesn't show storage")
    XCTAssertNil(sampler.latest.memoryUsed)
  }

  func testOnlyVisibleReadingsAreSampled() {
    var storageReads = 0
    let sampler = SystemMetricsSampler(
      makeLocation: { XCTFail("System Monitor doesn't use location"); return FakeLocation() },
      readFreeStorage: { storageReads += 1; return 42 })
    let memory = sampler.begin(.init(metrics: [.memory]))
    XCTAssertNotNil(sampler.latest.memoryUsed)
    XCTAssertEqual(storageReads, 0)
    let storage = sampler.begin(.init(metrics: [.storage], isFloating: true))
    XCTAssertEqual(sampler.latest.freeStorage, 42, "Read as soon as it's shown")
    sampler.end(memory)
    XCTAssertNil(sampler.latest.memoryUsed)
    XCTAssertEqual(sampler.latest.freeStorage, 42)
    sampler.end(storage)
    XCTAssertEqual(sampler.latest, .placeholder)
  }

  func testDeniedLocationIsNotShownAsWaiting() {
    let location = FakeLocation()
    location.authorizationStatus = .denied
    let sampler = SystemMetricsSampler(makeLocation: { location })
    let use = sampler.begin(.init(showsSpeed: true))
    XCTAssertEqual(location.starts, 0)
    let snapshot = FloatingToolConfiguration(kind: .speedometer).snapshot(elapsed: 0, date: Date(), metrics: sampler.latest)
    XCTAssertEqual(snapshot.detail, "Location is off for Cod")
    sampler.end(use)
    XCTAssertFalse(sampler.latest.isLocationDenied)
  }

  // MARK: T1 and T2: timers

  func testClosingATimerCancelsItsAlarmEvenWhenNothingElseHoldsIt() async throws {
    for keepsRunning in [false, true] {
      let alarms = AlarmSpy()
      var configuration = FloatingToolConfiguration(kind: .countdown)
      configuration.alarmWhenFinished = true
      configuration.keepTimerRunningOnClose = keepsRunning
      var session: FloatingToolSession? = .init(configuration: configuration, alarmScheduler: alarms)
      weak var released = session
      session?.resume()
      await session?.waitForAlarmUpdate()
      XCTAssertEqual(alarms.scheduled, 1)
      session?.pictureInPictureDidClose()
      session = nil
      try await wait(1) { released == nil }
      XCTAssertEqual(alarms.cancelled, keepsRunning ? 0 : 1)
      XCTAssertNil(released, "The session isn't kept afterwards")
    }
  }

  func testClosingATimerWhileItsAlarmIsBeingScheduledStillCancelsIt() async throws {
    let alarms = AlarmSpy()
    alarms.delay = .milliseconds(150)
    var configuration = FloatingToolConfiguration(kind: .countdown)
    configuration.alarmWhenFinished = true
    configuration.keepTimerRunningOnClose = false
    var session: FloatingToolSession? = .init(configuration: configuration, alarmScheduler: alarms)
    session?.resume()
    try await Task.sleep(for: .milliseconds(40))
    session?.pictureInPictureDidClose()
    session = nil
    try await wait(2) { alarms.cancelled > 0 }
    XCTAssertEqual(alarms.log, ["schedule", "cancel"])
  }

  func testASuggestedEventDateIsSettledOnce() throws {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "America/New_York"))
    // The night before clocks go forward.
    let now = try XCTUnwrap(calendar.date(from: .init(year: 2026, month: 3, day: 7, hour: 23, minute: 58)))
    let date = FloatingToolConfiguration.defaultEventDate(after: now, calendar: calendar)
    XCTAssertEqual(calendar.dateComponents([.day, .hour], from: date), .init(day: 8, hour: 9))

    var event = FloatingToolConfiguration(kind: .event)
    event.fixEventDate(now: now)
    let settled = event.eventDate
    event.fixEventDate(now: now.addingTimeInterval(86_400 * 3))
    XCTAssertEqual(event.eventDate, settled)
    let decoded = try JSONDecoder().decode(FloatingToolConfiguration.self, from: JSONEncoder().encode(event))
    XCTAssertEqual(decoded.eventDate, settled)
    XCTAssertFalse(FloatingToolSession(configuration: .init(kind: .event)).configuration.needsEventDate)
    var clock = FloatingToolConfiguration(kind: .clock)
    clock.fixEventDate()
    XCTAssertNil(clock.storedEventDate)
  }

  func testUndatedEventsFromEarlierBuildsGetALastingDate() throws {
    let undated = [RecentFloat(configuration: .init(kind: .event), starred: true)]
    defaults.set(try JSONEncoder().encode(undated), forKey: recentToolsKey)
    let date = try XCTUnwrap(RecentFloats(defaults: defaults).items.first?.configuration.storedEventDate)
    XCTAssertEqual(RecentFloats(defaults: defaults).items.first?.configuration.storedEventDate, date)

    let card = [SavedReference(name: "Launch", detail: "", tool: .init(kind: .event))]
    try JSONEncoder().encode(card).write(to: directory.appendingPathComponent("index.json"))
    let saved = try XCTUnwrap(SavedReferenceStore(directory: directory).items.first?.tool?.storedEventDate)
    XCTAssertEqual(SavedReferenceStore(directory: directory).items.first?.tool?.storedEventDate, saved)
  }

  // MARK: M1: image sets

  func testACancelledImageSetLeavesNothingBehind() async throws {
    let files = { (try? FileManager.default.contentsOfDirectory(atPath: Slideshow.directory.path)
      .filter { $0.hasSuffix(".jpg") }.count) ?? 0 }
    let before = files()
    var staged: Slideshow.Staged? = try .init()
    let large = try XCTUnwrap(picture(size: .init(width: 3_000, height: 2_000)).pngData())
    try await Slideshow.add(large, to: XCTUnwrap(staged))
    XCTAssertEqual(files(), before, "Not part of the stored sets yet")
    staged = nil
    XCTAssertEqual(files(), before)
    XCTAssertEqual((try? FileManager.default.contentsOfDirectory(atPath: Slideshow.stagingDirectory.path))?.count ?? 0, 0)
  }

  func testAPreparedImageSetKeepsItsOrderAtTheStoredSize() async throws {
    let staged = try Slideshow.Staged()
    for (color, size) in [(UIColor.red, CGSize(width: 3_000, height: 2_000)), (.blue, CGSize(width: 300, height: 200))] {
      try await Slideshow.add(XCTUnwrap(picture(color, size: size).pngData()), to: staged)
    }
    let names = try staged.publish()
    defer { names.forEach { try? FileManager.default.removeItem(at: Slideshow.directory.appendingPathComponent($0)) } }
    XCTAssertEqual(names.count, 2)
    let widths = names.map { Slideshow.image(named: $0)?.pixelSize.width }
    XCTAssertEqual(widths, [CGFloat(Slideshow.storedEdge), 300])
  }

  // MARK: V1 and V2: video

  func testASpeedChangedWhileFloatingIsRemembered() async throws {
    let coordinator = coordinator(isPro: true, pip: PiPPinController(isSupported: true))
    let clip = try await FloatingClip.make(from: picture(size: .init(width: 80, height: 40)))
    let reference = try await VideoReference.copy(from: clip)
    coordinator.floatVideo(reference, options: .init(speed: 1.5, section: 0.2...1.4))
    coordinator.videoSpeedDidChange(2, for: reference) // Before its first save finishes.
    try await wait { reference.snapID != nil }
    let id = try XCTUnwrap(reference.snapID)
    let options = { coordinator.store.snaps.first { $0.id == id }?.videoOptions }
    try await wait(2) { options()?.speed == 2 }
    XCTAssertEqual(options(), .init(speed: 2, section: 0.2...1.4))
    coordinator.videoSpeedDidChange(0.5, for: reference)
    XCTAssertEqual(options(), .init(speed: 0.5, section: 0.2...1.4))
    XCTAssertEqual(coordinator.store.snaps.count, 1)
    coordinator.pip.stop()
    coordinator.videoSpeedDidChange(1.25, for: reference)
    XCTAssertEqual(options()?.speed, 0.5, "Only the floating video is updated")
  }

  func testAVideoIsSilentUntilItsSectionIsReady() async throws {
    let clip = try await FloatingClip.make(from: picture(size: .init(width: 80, height: 40)))
    let reference = try await VideoReference.copy(from: clip)
    let playback = FloatingVideoPlayback(reference: reference, sound: true, options: .init(section: 0.5...1.5))
    defer { playback.stop() }
    XCTAssertTrue(playback.player.isMuted)
    playback.player.play()
    let isCued = await playback.cueStart()
    XCTAssertTrue(isCued)
    XCTAssertEqual(playback.player.currentTime().seconds, 0.5, accuracy: 0.01)
    XCTAssertEqual(playback.player.rate, 0)
    XCTAssertTrue(playback.player.isMuted)
    playback.activate()
    XCTAssertFalse(playback.player.isMuted)
    playback.setSound(false)
    XCTAssertTrue(playback.player.isMuted)
  }

  // MARK: M2 and M3: documents

  private func pdf(pages: [String]) throws -> PDFReference {
    let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { context in
      for text in pages {
        context.beginPage()
        (text as NSString).draw(in: CGRect(x: 36, y: 36, width: 540, height: 720),
                                withAttributes: [.font: UIFont.systemFont(ofSize: 10)])
      }
    }
    return try PDFReference(data: data)
  }

  func testALongDocumentSaysItWasCutOffAndCanBeReadInParts() async throws {
    let reference = try pdf(pages: (1...6).map { "Page \($0) " + String(repeating: "word ", count: 100) })
    let short = try await reference.readScript()
    XCTAssertFalse(short.isCutOff)
    XCTAssertTrue(short.text.contains("Page 6"))
    let cut = try await reference.readScript(limit: 900)
    XCTAssertTrue(cut.isCutOff)
    XCTAssertLessThanOrEqual(cut.text.count, 900)
    XCTAssertEqual(cut.lastPage, 2, "Later pages aren't read")
    let later = try await reference.readScript(pages: 5...6)
    XCTAssertTrue(later.text.hasPrefix("Page 5"))
    let exact = try await reference.readScript(limit: short.text.count)
    XCTAssertFalse(exact.isCutOff, "Exactly at the limit is complete")
  }

  func testALongTextFileSaysOnlyTheStartWasOpened() throws {
    for extra in [0, 1] {
      let url = directory.appendingPathComponent("long.txt")
      let text = String(repeating: "é", count: DocumentImport.maximumTextCharacters + extra)
      try Data(text.utf8).write(to: url)
      let imported = try DocumentImport.read(at: url, type: .plainText)
      XCTAssertEqual(imported.text.count, DocumentImport.maximumTextCharacters)
      XCTAssertEqual(imported.isCutOff, extra > 0)
    }
    // Far past the limit, cut through the middle of a character.
    let url = directory.appendingPathComponent("huge.txt")
    try Data(("a" + String(repeating: "日本", count: 400_000)).utf8).write(to: url)
    let imported = try DocumentImport.read(at: url, type: .plainText)
    XCTAssertTrue(imported.isCutOff)
    XCTAssertTrue(imported.text.hasPrefix("a日本日本"))
  }

  func testOlderAndMarkedTextEncodingsAreReadCorrectly() {
    XCTAssertEqual(DocumentImport.decode(Data([0x43, 0x61, 0x66, 0xE9])), "Café", "Latin 1, an even number of bytes")
    XCTAssertEqual(DocumentImport.decode(Data([0x43, 0x61, 0x66, 0xE9, 0x21])), "Café!")
    XCTAssertEqual(DocumentImport.decode(Data([0x93, 0x48, 0x69, 0x94])), "“Hi”", "Windows quotation marks")
    XCTAssertEqual(DocumentImport.decode(Data("Café 日本".utf8)), "Café 日本")
    XCTAssertEqual(DocumentImport.decode(Data([0xEF, 0xBB, 0xBF]) + Data("Hi".utf8)), "Hi")
    XCTAssertEqual(DocumentImport.decode(Data([0xFF, 0xFE]) + "日本".data(using: .utf16LittleEndian)!), "日本")
    XCTAssertEqual(DocumentImport.decode(Data([0xFE, 0xFF]) + "日本".data(using: .utf16BigEndian)!), "日本")
  }

  func testPageNumbersAcceptLocalDigits() {
    XCTAssertEqual(PDFPageSelection.index("٢", count: 4), 1)
    XCTAssertEqual(PDFPageSelection.index(" ۱۲ ", count: 20), 11)
    XCTAssertEqual(PDFPageSelection.index("३", count: 4), 2)
    for input in ["", "٠", "٥", "1.5", "١٫٥", "½", "²", "二", "99999999999999999999999"] {
      XCTAssertNil(PDFPageSelection.index(input, count: 4), input)
    }
  }

  func testAnOversizedShortcutFileIsRefusedBeforeItIsCopied() throws {
    let source = directory.appendingPathComponent("big.pdf")
    try Data(count: 2_000).write(to: source)
    let copies = { (try? FileManager.default.contentsOfDirectory(atPath: IntentFileCopy.folder.path).count) ?? 0 }
    let before = copies()
    XCTAssertThrowsError(try IntentFileCopy.store(
      source: source, data: nil, name: "big.pdf", maximumBytes: 1_999, tooLarge: DocumentImport.ImportError.tooLarge)
    ) { XCTAssertEqual($0 as? DocumentImport.ImportError, .tooLarge) }
    XCTAssertEqual(copies(), before)
    let copy = try IntentFileCopy.store(
      source: source, data: nil, name: "big.pdf", maximumBytes: 2_000, tooLarge: DocumentImport.ImportError.tooLarge)
    XCTAssertTrue(FileManager.default.fileExists(atPath: copy.path))
    IntentFileCopy.remove(copy)
    XCTAssertTrue(IntentFileCopy.Kind.document.accepts(.pdf))
    XCTAssertFalse(IntentFileCopy.Kind.document.accepts(.movie))
    XCTAssertTrue(IntentFileCopy.Kind.video.accepts(.mpeg4Movie))
  }

  // MARK: W2: shared links

  func testTheNewestShareWins() throws {
    let link = URL(string: "https://example.com/video")!
    let now = Date()
    // Link, then a newer image.
    let coordinator = coordinator(isPro: true)
    let links = SharedLinkHandoff(container: { [directory] in directory })
    let images = QuickFloatHandoff(container: { [directory] in directory })
    try links.store(link, now: now.addingTimeInterval(-20))
    try images.store(picture(), now: now.addingTimeInterval(-10))
    XCTAssertFalse(coordinator.receiveSharedLink(now: now))
    XCTAssertNil(coordinator.route)
    XCTAssertNotNil(images.automaticStartDate(now: now), "The image still floats by itself")
    XCTAssertEqual(coordinator.waitingLink?.url, link, "The older link waits for a tap")
    XCTAssertFalse(coordinator.receiveSharedLink(now: now), "It never opens by itself later")

    // Then a newer link.
    let newer = URL(string: "https://example.com/newer")!
    try links.store(newer, now: now.addingTimeInterval(-5))
    XCTAssertTrue(coordinator.receiveSharedLink(now: now))
    guard case .web(let opened)? = coordinator.route?.kind else { return XCTFail("The link should open") }
    XCTAssertEqual(opened, newer)
    XCTAssertNil(coordinator.waitingLink, "A new share replaces the older link")
  }

  func testALinkIsNotLostAtTheProScreen() throws {
    let coordinator = coordinator()
    let links = SharedLinkHandoff(container: { [directory] in directory })
    try links.store(URL(string: "https://example.com/video")!)
    XCTAssertTrue(coordinator.receiveSharedLink())
    XCTAssertEqual(coordinator.proPrompt?.feature, .video)
    let waiting = try XCTUnwrap(coordinator.waitingLink)
    coordinator.proPrompt = nil
    XCTAssertFalse(coordinator.receiveSharedLink(), "It doesn't reopen the Pro screen by itself")
    XCTAssertNil(coordinator.proPrompt)

    let subscribed = self.coordinator(isPro: true)
    subscribed.openSharedLink(waiting)
    guard case .web? = subscribed.route?.kind else { return XCTFail("The link opens with Pro") }
    XCTAssertNil(subscribed.waitingLink)
    XCTAssertNil(links.waiting())
  }

  func testExpiredLinksAreDeletedTheNextTimeCodLooks() throws {
    let links = SharedLinkHandoff(container: { [directory] in directory })
    let folder = directory.appendingPathComponent("Shared Link")
    let files = { (try? FileManager.default.contentsOfDirectory(atPath: folder.path).count) ?? 0 }
    let now = Date()
    try links.store(URL(string: "https://example.com")!, now: now.addingTimeInterval(-301))
    XCTAssertEqual(files(), 1)
    XCTAssertNil(links.waiting(now: now))
    XCTAssertEqual(files(), 0)
    try links.store(URL(string: "https://example.com")!, now: now)
    links.deferPending(now: now)
    XCTAssertNotNil(links.waiting(now: now.addingTimeInterval(80_000)))
    XCTAssertNil(links.waiting(now: now.addingTimeInterval(86_500)))
    XCTAssertEqual(files(), 0)
  }

  func testRemovingAnOpenedLinkKeepsOneSharedMeanwhile() throws {
    let links = SharedLinkHandoff(container: { [directory] in directory })
    try links.store(URL(string: "https://example.com/first")!)
    let first = try XCTUnwrap(links.pending())
    try links.store(URL(string: "https://example.com/second")!)
    links.remove(first.id)
    XCTAssertEqual(links.pending()?.url.lastPathComponent, "second")
  }
}

// MARK: - Fakes

private final class FakeLocation: SpeedLocationSource {
  weak var delegate: CLLocationManagerDelegate?
  var authorizationStatus: CLAuthorizationStatus = .authorizedWhenInUse
  var desiredAccuracy: CLLocationAccuracy = 0
  var activityType: CLActivityType = .other
  var allowsBackgroundLocationUpdates = false
  var showsBackgroundLocationIndicator = false
  var pausesLocationUpdatesAutomatically = true
  var starts = 0, stops = 0
  func requestWhenInUseAuthorization() {}
  func startUpdatingLocation() { starts += 1 }
  func stopUpdatingLocation() { stops += 1 }
}

@MainActor private final class AlarmSpy: FloatingTimerAlarmScheduling {
  var delay: Duration?
  var log: [String] = []
  var scheduled: Int { log.filter { $0 == "schedule" }.count }
  var cancelled: Int { log.filter { $0 == "cancel" }.count }
  func schedule(id: UUID, after duration: TimeInterval) async throws -> Date {
    if let delay { try await Task.sleep(for: delay) }
    log.append("schedule")
    return Date().addingTimeInterval(duration)
  }
  func cancel(id: UUID) throws { log.append("cancel") }
}
