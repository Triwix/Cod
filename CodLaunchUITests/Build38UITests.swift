import XCTest

/// PDF crops need Pro, scripts reopen with their own text, and both clear
/// screens remove the same things.
final class Build38UITests: XCTestCase {
    private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")

    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("These checks use disposable simulator data.")
        #endif
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        // Leave the remembered test tier on Pro, as Build32UITests does.
        launch()
        cod.terminate()
    }

    func testAFreeUserIsAskedForProBeforeAPDFCropFloats() {
        launch(["--free-tier-ui-test"])
        openPDF()
        cod.segmentedControls["pdf-mode"].buttons["One Page"].tap()
        let crop = cod.buttons["crop-pdf-region"]
        reveal(crop)
        crop.tap()
        XCTAssertTrue(cod.buttons["cancel-selection"].waitForExistence(timeout: 5), "Cropping stays free")
        let canvas = cod.descendants(matching: .any).matching(identifier: "crop-canvas").firstMatch
        canvas.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.35))
            .press(forDuration: 0.1, thenDragTo: canvas.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.6)))
        cod.scrollViews.buttons["Float"].tap()
        let subtitle = cod.staticTexts["pro-subtitle"]
        XCTAssertTrue(subtitle.waitForExistence(timeout: 5), cod.debugDescription)
        capture("38 - Pro screen from a PDF crop")
        cod.buttons["pro-close"].tap()
        XCTAssertTrue(cod.buttons["cancel-selection"].waitForExistence(timeout: 5), "The crop is still there")
        cod.buttons["cancel-selection"].tap()
    }

    func testEditingARecentScriptShowsItsText() {
        launch()
        openPDF()
        let use = cod.buttons["pdf-use-text"]
        reveal(use)
        use.tap()
        let float = cod.buttons["float-tool"]
        XCTAssertTrue(float.waitForExistence(timeout: 8), cod.debugDescription)
        float.tap()
        sleep(2) // The simulator can't float; the script is still in Recents.
        relaunch()
        let recent = cod.buttons["recent-teleprompter"].firstMatch
        reveal(recent)
        XCTAssertTrue(recent.exists, cod.debugDescription)
        recent.press(forDuration: 1.2)
        let edit = cod.buttons["Edit Before Floating"]
        XCTAssertTrue(edit.waitForExistence(timeout: 5), cod.debugDescription)
        edit.tap()
        let script = cod.textViews.matching(NSPredicate(format: "value CONTAINS 'COD PDF PAGE 1'")).firstMatch
        XCTAssertTrue(script.waitForExistence(timeout: 8), cod.debugDescription)
        capture("38 - Recent script - its own text")
        // The user's own draft isn't replaced by looking at it.
        relaunch()
        let text = cod.buttons["tool-text"]
        reveal(text)
        text.tap()
        XCTAssertTrue(cod.textViews["floating-text-editor"].waitForExistence(timeout: 5))
        XCTAssertFalse((cod.textViews["floating-text-editor"].value as? String ?? "").contains("COD PDF PAGE 1"))
    }

    func testDeleteEverythingInSettingsRemovesScriptsAndWebPages() {
        launch()
        openPDF()
        let use = cod.buttons["pdf-use-text"]
        reveal(use)
        use.tap()
        XCTAssertTrue(cod.buttons["float-tool"].waitForExistence(timeout: 8))
        cod.buttons["float-tool"].tap()
        sleep(2)
        relaunch()
        cod.buttons["open-web-video"].tap()
        let address = cod.textFields["web-address"]
        XCTAssertTrue(address.waitForExistence(timeout: 5))
        address.typeText("example.com\n")
        sleep(2)
        cod.navigationBars.buttons["Close"].tap()
        cod.tabBars.buttons["Recents"].tap()
        XCTAssertTrue(cod.buttons["recents-link"].firstMatch.waitForExistence(timeout: 5), cod.debugDescription)

        cod.tabBars.buttons["Settings"].tap()
        let clear = cod.buttons["clear-history"]
        reveal(clear)
        clear.tap()
        let delete = cod.buttons["Delete Everything, Including Starred"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), cod.debugDescription)
        capture("38 - Settings - Clear Recents")
        delete.tap()
        let off = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == false"), object: clear)
        XCTAssertEqual(XCTWaiter.wait(for: [off], timeout: 8), .completed)
        cod.tabBars.buttons["Recents"].tap()
        XCTAssertTrue(cod.staticTexts["Nothing floated yet"].waitForExistence(timeout: 5), cod.debugDescription)
        cod.tabBars.buttons["Float"].tap()
        XCTAssertFalse(cod.buttons["recent-teleprompter"].exists)
    }

    // MARK: Helpers

    private func launch(_ extra: [String] = []) {
        cod.terminate()
        cod.launchArguments = ["--launch-ui-test"] + extra
        cod.launch()
        XCTAssertTrue(cod.navigationBars["Cod"].waitForExistence(timeout: 8))
    }

    private func relaunch() { launch() }

    private func openPDF() {
        let lab = XCUIApplication()
        lab.launch()
        lab.buttons["Open Test PDF In"].tap()
        let cell = lab.cells.matching(NSPredicate(format: "label CONTAINS[c] 'Cod Test'")).firstMatch
        if !cell.waitForExistence(timeout: 5), lab.cells["More"].exists { lab.cells["More"].tap() }
        XCTAssertTrue(cell.waitForExistence(timeout: 8))
        cell.tap()
        XCTAssertTrue(cod.segmentedControls["pdf-mode"].waitForExistence(timeout: 10), cod.debugDescription)
    }

    private func reveal(_ element: XCUIElement) {
        let list = cod.collectionViews.firstMatch
        for _ in 0..<10 where !(element.exists && element.isHittable) {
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
