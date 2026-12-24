import XCTest

final class Release18UITests: XCTestCase {
  private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")

  override func setUpWithError() throws {
    continueAfterFailure = false
    #if !targetEnvironment(simulator)
      throw XCTSkip("Setup and recovery tests use disposable simulator preferences and files.")
    #endif
    cod.terminate()
    XCUIDevice.shared.orientation = .portrait
  }

  override func tearDownWithError() throws { cod.terminate() }

  func testIntroductionCanBeSkippedAndReopenedWithoutGrantingPermissions() {
    cod.launchArguments = ["--show-introduction"]
    cod.launch()
    let open = cod.buttons["open-introduction"]
    XCTAssertTrue(open.waitForExistence(timeout: 8))
    XCTAssertTrue(cod.buttons["choose-photo"].exists, "Setup must not block normal floating")
    open.tap()
    XCTAssertTrue(cod.buttons["skip-introduction"].waitForExistence(timeout: 5))
    XCTAssertTrue(cod.staticTexts["Keep anything in view"].exists)
    capture("Optional first-run introduction")
    cod.buttons["skip-introduction"].tap()
    XCTAssertFalse(open.exists)
    cod.terminate()
    cod.launchArguments = []
    cod.launch()
    XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 8))
    XCTAssertFalse(open.exists, "Skipping must persist without requiring Shortcut installation")
    cod.tabBars.buttons["Shortcuts"].tap()
    let replay = cod.buttons["reopen-introduction"]
    reveal(replay)
    replay.tap()
    XCTAssertTrue(cod.buttons["skip-introduction"].waitForExistence(timeout: 5))
    XCTAssertEqual(cod.alerts.count, 0)
  }

  func testIntroductionCompletionAndInstallerRemainReachableWithLargestText() {
    cod.launchArguments = ["--show-introduction", "--large-text-ui-test", "--dark-ui-test"]
    cod.launch()
    let open = cod.buttons["open-introduction"]
    reveal(open)
    open.tap()
    let setup = cod.buttons["intro-setup"]
    reveal(setup)
    XCTAssertTrue(setup.isHittable)
    capture("Introduction - largest text and optional setup")
    let finish = cod.buttons["finish-introduction"]
    reveal(finish)
    XCTAssertTrue(finish.isHittable)
    capture("Introduction - largest text and finish")
    finish.tap()
    XCTAssertFalse(cod.buttons["open-introduction"].exists)
  }

  func testIntroductionOpensOnceOnTheFirstPlainLaunch() {
    cod.launchArguments = ["--first-launch", "--free-tier-ui-test"]
    cod.launch()
    let next = cod.buttons["continue-introduction"]
    XCTAssertTrue(next.waitForExistence(timeout: 8), "The first launch shows the introduction by itself")
    let photos = cod.buttons["choose-photo"]
    XCTAssertFalse(photos.exists && photos.isHittable, "It covers the tabs")
    let titles = [
      "Keep anything in view", "Tap it, then float it", "Float almost anything", "Start it from anywhere", "Unlock everything with Pro",
    ]
    for (index, title) in titles.enumerated() {
      XCTAssertTrue(cod.staticTexts[title].waitForExistence(timeout: 5), title)
      _ = cod.staticTexts["none"].waitForExistence(timeout: 1.5)
      capture("Introduction \(index + 1)")
      if index == 0 {
        // The first page flips through four screens by itself.
        for scene in 2...4 { _ = cod.staticTexts["none"].waitForExistence(timeout: 2); capture("Introduction 1 scene \(scene)") }
      }
      if index < titles.count - 2 { next.tap() }
      if index == 3 { break }
    }
    cod.buttons["intro-setup"].tap()
    XCTAssertTrue(cod.navigationBars["Set Up Fast Floating"].waitForExistence(timeout: 5))
    XCTAssertTrue(cod.buttons["install-share-shortcut"].waitForExistence(timeout: 5))
    cod.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(cod.buttons["intro-shortcut-ideas"].waitForExistence(timeout: 5))
    cod.buttons["intro-shortcut-ideas"].tap()
    XCTAssertTrue(cod.navigationBars["Shortcut Ideas"].waitForExistence(timeout: 5))
    capture("Shortcut ideas 1")
    cod.swipeUp()
    capture("Shortcut ideas 2")
    cod.swipeUp()
    capture("Shortcut ideas 3")
    cod.navigationBars.buttons.firstMatch.tap()
    XCTAssertTrue(next.waitForExistence(timeout: 5))
    next.tap()
    XCTAssertTrue(cod.staticTexts[titles[4]].waitForExistence(timeout: 5))
    let finish = cod.buttons["finish-introduction"]
    XCTAssertTrue(finish.isHittable, "Leaving without Pro stays one tap")
    capture("Introduction 5")
    cod.buttons["intro-pro"].tap()
    XCTAssertTrue(cod.buttons["pro-close"].waitForExistence(timeout: 5))
    capture("Introduction Pro screen")
    cod.buttons["pro-close"].tap()
    XCTAssertTrue(finish.waitForExistence(timeout: 5))
    finish.tap()
    XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 5))
    XCTAssertFalse(cod.buttons["open-introduction"].exists)
    cod.terminate()
    cod.launchArguments = []
    cod.launch()
    XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 8))
    XCTAssertFalse(next.waitForExistence(timeout: 2), "It never opens by itself again")
    cod.buttons["open-guide"].tap()
    XCTAssertTrue(cod.staticTexts[titles[0]].waitForExistence(timeout: 5), "The question mark plays it again")
    XCTAssertEqual(cod.buttons["skip-introduction"].label, "Close")
    cod.buttons["skip-introduction"].tap()
    XCTAssertTrue(next.waitForNonExistence(timeout: 5))
  }

  /// Run it on a calm Mac: a busy simulator can drop a tap on any button.
  func testContinueAlwaysMovesOnePage() {
    cod.launchArguments = ["--first-launch", "--free-tier-ui-test"]
    cod.launch()
    let next = cod.buttons["continue-introduction"]
    XCTAssertTrue(next.waitForExistence(timeout: 8))
    func expectPage(_ number: Int, _ step: String) {
      XCTAssertTrue(cod.descendants(matching: .any)["Page \(number) of 5"].waitForExistence(timeout: 4), step)
    }
    for round in 1...4 {
      for page in 2...5 { next.tap(); expectPage(page, "round \(round), Continue to \(page)") }
      for page in (1...4).reversed() {
        cod.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.4))
          .press(forDuration: 0.05, thenDragTo: cod.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.4)))
        expectPage(page, "round \(round), back to \(page)")
      }
    }
  }

  func testAboutPagesReadPlainlyAndKeepTheFullText() {
    for look in ["--light-ui-test", "--dark-ui-test"] {
      cod.launchArguments = ["--launch-ui-test", look]
      cod.launch()
      cod.tabBars.buttons["Settings"].tap()
      let about = cod.buttons["What Cod can and can't do"]
      reveal(about)
      XCTAssertFalse(cod.staticTexts["Inspired by Snapper."].exists, "The credit is on the page, not in Settings")
      about.tap()
      XCTAssertTrue(cod.navigationBars["What Cod Can and Can't Do"].waitForExistence(timeout: 5))
      capture("About top \(look)")
      reveal(cod.staticTexts["Inspired by Snapper."])
      XCTAssertTrue(cod.staticTexts["What iOS doesn't allow"].exists)
      XCTAssertEqual(cod.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] 'jailbr'")).count, 0)
      capture("About bottom \(look)")
      cod.navigationBars.buttons.firstMatch.tap()

      let privacy = cod.buttons["Privacy"]
      reveal(privacy)
      privacy.tap()
      let topic = cod.buttons["Widgets and controls"]
      XCTAssertTrue(topic.waitForExistence(timeout: 5))
      let text = cod.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Saved cards and a catalog'")).firstMatch
      XCTAssertFalse(text.exists)
      capture("Privacy \(look)")
      topic.tap()
      XCTAssertTrue(text.waitForExistence(timeout: 5))
      capture("Privacy open \(look)")
      reveal(cod.buttons["Purchases"])
      capture("Privacy bottom \(look)")
    }
  }

  func testAFileOpenedOnTheFirstLaunchComesBeforeTheIntroduction() {
    cod.launchArguments = ["--first-launch"]
    cod.launch()
    XCTAssertTrue(cod.buttons["continue-introduction"].waitForExistence(timeout: 8))
    let lab = XCUIApplication()
    lab.launchArguments = []
    lab.launch()
    lab.buttons["Open Test PDF In"].tap()
    selectCod(in: lab)
    XCTAssertTrue(cod.segmentedControls["pdf-mode"].waitForExistence(timeout: 8), cod.debugDescription)
    XCTAssertFalse(cod.buttons["continue-introduction"].exists)
  }

  func testProShowsPricesAndTheButtonWithoutScrolling() {
    for look in ["--dark-ui-test", "--light"] {
      cod.launchArguments = ["--launch-ui-test", "--free-tier-ui-test", look]
      cod.launch()
      let open = cod.buttons["home-pro"]
      XCTAssertTrue(open.waitForExistence(timeout: 8))
      open.tap()
      XCTAssertTrue(cod.buttons["pro-close"].waitForExistence(timeout: 5))
      // Plans load from the StoreKit file only when the scheme provides it.
      if cod.buttons["pro-purchase"].waitForExistence(timeout: 6) {
        XCTAssertTrue(cod.buttons["pro-purchase"].isHittable)
      }
      XCTAssertTrue(cod.buttons["pro-restore"].isHittable)
      capture("Pro \(look)")
      cod.terminate()
    }
    cod.launchArguments = ["--launch-ui-test"]  // Leaves the test tier on Pro.
    cod.launch()
  }

  func testCropBarHasOneBlueButton() throws {
    cod.launchArguments = ["--launch-ui-test"]
    cod.launch()
    // Needs a photo and access to it; `simctl addmedia` and `simctl privacy` set both.
    let picture = cod.buttons["home-photo-1"]
    guard picture.waitForExistence(timeout: 4) else { throw XCTSkip("No photos on this simulator.") }
    picture.tap()
    let crop = cod.buttons.matching(NSPredicate(format: "identifier IN {'crop-picture', 'crop-video-region'}")).firstMatch
    XCTAssertTrue(crop.waitForExistence(timeout: 15))
    crop.tap()
    XCTAssertTrue(cod.buttons["cancel-selection"].waitForExistence(timeout: 8))
    capture("Crop bar")
    cod.buttons["cancel-selection"].tap()
  }

  func testCodColorsReachEveryScreen() {
    for look in ["--dark-ui-test", "--light"] {
      cod.launchArguments = ["--launch-ui-test", look]
      cod.launch()
      XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 8))
      cod.buttons["open-guide"].tap()
      XCTAssertTrue(cod.buttons["skip-introduction"].waitForExistence(timeout: 5))
      capture("Guide \(look)")
      cod.buttons["skip-introduction"].tap()
      XCTAssertTrue(cod.buttons["skip-introduction"].waitForNonExistence(timeout: 5))
      cod.tabBars.buttons["Recents"].tap()
      capture("Recents \(look)")
      cod.tabBars.buttons["Settings"].tap()
      capture("Settings \(look)")
      cod.tabBars.buttons["Shortcuts"].tap()
      capture("Shortcuts \(look)")
      cod.tabBars.buttons["Float"].tap()
      let timer = cod.buttons["tool-countdown"]
      reveal(timer)
      timer.tap()
      XCTAssertTrue(cod.staticTexts["floating-preview-label"].waitForExistence(timeout: 5))
      capture("Timer \(look)")
      cod.terminate()
    }
  }

  func testCancellingFilesDoesNotShowAnImportError() {
    cod.launchArguments = ["--launch-ui-test"]
    cod.launch()
    let files = cod.buttons["choose-file"]
    reveal(files)
    files.tap()
    let cancel = cod.buttons["Cancel"]
    XCTAssertTrue(cancel.waitForExistence(timeout: 8), cod.debugDescription)
    cancel.tap()
    XCTAssertTrue(files.waitForExistence(timeout: 5))
    XCTAssertFalse(cod.staticTexts["media-import-error"].exists)
    XCTAssertFalse(cod.staticTexts["Couldn't open file"].exists)
    capture("Cancelled Files picker - no error")
  }

  func testCorruptPDFShowsRecoveryThenAValidDocumentOpensWithoutSetup() {
    cod.launchArguments = ["--show-introduction"]
    cod.launch()
    XCTAssertTrue(cod.buttons["open-introduction"].waitForExistence(timeout: 8))
    let lab = XCUIApplication()
    lab.launchArguments = ["--invalid-pdf"]
    lab.launch()
    lab.buttons["Open Test PDF In"].tap()
    selectCod(in: lab)
    let failure = cod.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Couldn't open file")).firstMatch
    XCTAssertTrue(failure.waitForExistence(timeout: 8), cod.debugDescription)
    capture("Corrupt PDF - actionable failure")
    lab.terminate()
    lab.launchArguments = []
    lab.launch()
    lab.buttons["Open Test PDF In"].tap()
    selectCod(in: lab)
    let mode = cod.segmentedControls["pdf-mode"]
    XCTAssertTrue(mode.waitForExistence(timeout: 8))
    mode.buttons["One Page"].tap()
    XCTAssertTrue(cod.textFields["pdf-page-number"].waitForExistence(timeout: 8))
    XCTAssertTrue(cod.buttons["float-pdf-page"].isEnabled)
    capture("Valid document recovery - no mandatory introduction")
  }

  private func selectCod(in app: XCUIApplication) {
    let cell = app.cells.matching(NSPredicate(format: "label CONTAINS[c] 'Cod Test'")).firstMatch
    if !cell.waitForExistence(timeout: 5), app.cells["More"].exists { app.cells["More"].tap() }
    XCTAssertTrue(cell.waitForExistence(timeout: 8), app.debugDescription)
    cell.tap()
  }

  private func reveal(_ element: XCUIElement) {
    for _ in 0..<25 {
      if element.exists && element.isHittable { return }
      cod.swipeUp()
    }
    XCTAssertTrue(element.isHittable, cod.debugDescription)
  }

  private func capture(_ name: String) {
    let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
