import XCTest

/// Remembered video speed, web pages in Recents and PDF text as a script.
final class Build37UITests: XCTestCase {
    private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")

    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("These checks use disposable simulator data.")
        #endif
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        cod.terminate()
        cod.launchArguments = ["--launch-ui-test"]
        cod.launch()
        XCTAssertTrue(cod.navigationBars["Cod"].waitForExistence(timeout: 8))
    }

    override func tearDownWithError() throws { cod.terminate() }

    func testAVideoFromRecentsKeepsItsSpeed() {
        open("Open Test Video In")
        XCTAssertTrue(cod.buttons["float-video"].waitForExistence(timeout: 10), cod.debugDescription)
        let speed = cod.buttons["video-speed"]
        reveal(speed)
        speed.tap()
        cod.buttons["1.5×"].tap()
        cod.buttons["float-video"].tap()
        // The simulator has no Picture in Picture; floating still saves the item.
        sleep(2)
        cod.buttons["Close"].tap()
        cod.tabBars.buttons["Recents"].tap()
        // Starred videos come first; the one just floated is the first under Recent.
        let heading = cod.staticTexts["library-history-heading"]
        XCTAssertTrue(heading.waitForExistence(timeout: 8), cod.debugDescription)
        let videos = cod.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Float video again'"))
        let row = videos.allElementsBoundByIndex
            .filter { $0.frame.minY > heading.frame.maxY }
            .min { $0.frame.minY < $1.frame.minY }
        XCTAssertNotNil(row, cod.debugDescription)
        row?.tap()
        let reopened = cod.buttons["video-speed"]
        XCTAssertTrue(cod.buttons["float-video"].waitForExistence(timeout: 10), cod.debugDescription)
        reveal(reopened)
        XCTAssertTrue(reopened.label.contains("1.5×"), reopened.label)
        capture("37 - Video - speed remembered")
        cod.buttons["Close"].tap()
    }

    func testAnOpenedPageIsListedInRecents() {
        let row = cod.buttons["open-web-video"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        let address = cod.textFields["web-address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5), cod.debugDescription)
        address.typeText("example.com\n")
        let float = cod.buttons["web-float"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: float)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 10), .completed)
        sleep(2) // Let the page title arrive.
        cod.navigationBars.buttons["Close"].tap()
        cod.tabBars.buttons["Recents"].tap()
        let link = cod.buttons["recents-link"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 5), cod.debugDescription)
        capture("37 - Recents - web page")
        link.tap()
        XCTAssertTrue(cod.textFields["web-address"].waitForExistence(timeout: 5))
        XCTAssertTrue((cod.textFields["web-address"].value as? String ?? "").contains("example.com"))
        cod.navigationBars.buttons["Close"].tap()
    }

    func testAPDFsTextOpensAsATeleprompterScript() {
        open("Open Test PDF In")
        XCTAssertTrue(cod.segmentedControls["pdf-mode"].waitForExistence(timeout: 10), cod.debugDescription)
        let use = cod.buttons["pdf-use-text"]
        reveal(use)
        XCTAssertTrue(use.exists, cod.debugDescription)
        use.tap()
        let prompter = cod.switches["text-teleprompter"]
        XCTAssertTrue(prompter.waitForExistence(timeout: 8), cod.debugDescription)
        XCTAssertEqual(prompter.value as? String, "1")
        let script = cod.textViews.matching(NSPredicate(format: "value CONTAINS 'COD PDF PAGE 1'")).firstMatch
        XCTAssertTrue(script.waitForExistence(timeout: 3), cod.debugDescription)
        capture("37 - PDF - text as script")
    }

    private func open(_ button: String) {
        let lab = XCUIApplication()
        lab.launch()
        lab.buttons[button].tap()
        let cell = lab.cells.matching(NSPredicate(format: "label CONTAINS[c] 'Cod Test'")).firstMatch
        if !cell.waitForExistence(timeout: 5), lab.cells["More"].exists { lab.cells["More"].tap() }
        XCTAssertTrue(cell.waitForExistence(timeout: 8)); cell.tap()
    }

    private func reveal(_ element: XCUIElement) {
        let list = cod.collectionViews.firstMatch
        for _ in 0..<8 where !(element.exists && element.isHittable) {
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.8))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.4))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
