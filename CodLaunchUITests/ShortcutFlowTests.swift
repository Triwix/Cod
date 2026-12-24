import XCTest

final class ShortcutFlowTests: XCTestCase {
    private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")
    private let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")

    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
            throw XCTSkip(
                "Installer tests replace disposable simulator Shortcuts; never replace a person's phone workflows.")
        #endif
        XCUIDevice.shared.orientation = .portrait
        shortcuts.terminate()
    }

    func testSignedShareShortcutImportsAndDeliversColdAndWarmImages() {
        continueAfterFailure = false
        install("Add Float with Cod", fromHome: true)
        cod.terminate()  // The Shortcut must launch Cod; never activate it for the assertion.
        let lab = XCUIApplication()
        lab.launch()
        runShareShortcut(in: lab, button: "Share Test Image", expectedSize: "300x200")
        lab.launch()
        runShareShortcut(in: lab, button: "Share Second Image", expectedSize: "148x92")
    }

    func testSignedScreenshotShortcutImportsAndCapturesTheScreen() {
        continueAfterFailure = false
        install("Add Screenshot Shortcut")
        cod.terminate()
        runInstalledShortcut()
        finishSystemHandoff()
        cod.tabBars.buttons["Float"].tap()
        XCTAssertTrue(cod.staticTexts["received-image-size"].waitForExistence(timeout: 8))
        XCTAssertFalse(cod.buttons["cancel-selection"].exists)
        print("SCREENSHOT SHORTCUT RECEIPT: \(cod.staticTexts["received-image-size"].label)")
    }

    func testSignedCropShortcutImportsAndOpensTheCropEditor() {
        continueAfterFailure = false
        install("Add Crop Shortcut")
        cod.terminate()
        runInstalledShortcut()
        finishSystemHandoff()
        // Crop With Cod always opens the editor; it must not float directly.
        XCTAssertTrue(cod.buttons["cancel-selection"].waitForExistence(timeout: 8), cod.debugDescription)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Crop Shortcut opened the editor"
        shot.lifetime = .keepAlways
        add(shot)
        cod.buttons["cancel-selection"].tap()
    }

    /// Runs the workflow just added, once Shortcuts itself is in front. The
    /// confirmation sheet can close before its library or editor appears.
    private func runInstalledShortcut() {
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 15), "Shortcuts must open after installing")
        let play = shortcuts.buttons.matching(NSPredicate(format: "label IN {'Run Shortcut', 'play', 'Run'}"))
            .firstMatch
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in play.exists && play.isHittable }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 20), .completed, shortcuts.debugDescription)
        play.tap()
    }

    private func install(_ button: String, fromHome: Bool = false) {
        cod.launchArguments = fromHome ? ["--show-float-setup"] : ["--launch-ui-test"]
        cod.launch()
        if !fromHome {
            cod.tabBars.buttons["Shortcuts"].tap()
            let guide = cod.buttons["Set up fast floating"]
            XCTAssertTrue(guide.waitForExistence(timeout: 5))
            guide.tap()
        }
        let install = cod.buttons[button]
        for _ in 0..<8 where !install.isHittable { cod.swipeUp() }
        XCTAssertTrue(install.exists, "The signed file must be bundled, not manual instructions")
        XCTAssertTrue(install.isHittable)
        install.tap()
        let target = cod.cells.matching(NSPredicate(format: "label == 'Shortcuts'")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 8))
        target.tap()
        // Imported workflows can be presented by either process. A button
        // behind another sheet still exists; only tap the foreground sheet.
        let surfaces = [shortcuts, cod]
        let available = NSPredicate { _, _ in
            surfaces.contains { app in app.state == .runningForeground && app.buttons.matching(identifier: "Add Shortcut").allElementsBoundByIndex.contains(where: \.isHittable) }
        }
        expectation(for: available, evaluatedWith: nil)
        waitForExpectations(timeout: 12)
        let addButton = surfaces.filter { $0.state == .runningForeground }
            .flatMap { $0.buttons.matching(identifier: "Add Shortcut").allElementsBoundByIndex }
            .first(where: \.isHittable)
        XCTAssertNotNil(addButton, "The native Add Shortcut confirmation must be on screen")
        addButton?.tap()
        // A busy simulator can drop one tap. Try once more if it did.
        if let addButton {
            let closed = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in !addButton.exists || !addButton.isHittable }, object: nil)
            if XCTWaiter.wait(for: [closed], timeout: 5) != .completed { addButton.tap() }
        }
        // Only replaces the diagnostic Shortcut installed by this test.
        if shortcuts.buttons["Replace"].waitForExistence(timeout: 2) {
            shortcuts.buttons["Replace"].tap()
        }
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "Signed Float with Cod installation"
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func runShareShortcut(in lab: XCUIApplication, button: String, expectedSize: String) {
        lab.buttons[button].tap()
        let sharingUI = XCUIApplication(bundleIdentifier: "com.apple.SharingUIService")
        let surfaces = [lab, sharingUI]
        let ready = NSPredicate { _, _ in surfaces.contains { $0.cells.count > 0 || $0.buttons["View More"].exists } }
        expectation(for: ready, evaluatedWith: nil)
        waitForExpectations(timeout: 8)
        let share = surfaces.first { $0.cells.count > 0 || $0.buttons["View More"].exists } ?? lab
        if share.buttons["View More"].exists { share.buttons["View More"].tap() }
        let moreActions = share.cells.matching(NSPredicate(format: "label == 'View More'")).firstMatch
        if moreActions.exists { moreActions.tap() }
        let action = share.cells.matching(NSPredicate(format: "label == 'Float with Cod'")).firstMatch
        for _ in 0..<6 where !action.isHittable { share.swipeUp() }
        XCTAssertTrue(action.waitForExistence(timeout: 5), share.debugDescription)
        action.tap()
        // iOS owns first-run prompts; don't mistake an untested prompt for a
        // successful handoff or manually launch the destination app here.
        finishSystemHandoff(expectedSize: expectedSize)
        let receipt = cod.staticTexts["received-image-size"]
        XCTAssertTrue(receipt.waitForExistence(timeout: 8))
        expectation(for: NSPredicate(format: "label == %@", "Received image \(expectedSize)"), evaluatedWith: receipt)
        waitForExpectations(timeout: 8)
        XCTAssertFalse(cod.buttons["cancel-selection"].exists)
    }

    private func finishSystemHandoff(expectedSize: String? = nil) {
        let systemUI = XCUIApplication(bundleIdentifier: "com.apple.ShortcutsUI")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let surfaces = [systemUI, springboard, shortcuts, XCUIApplication()]
        let inputDelivered: () -> Bool = {
            guard let expectedSize else { return self.cod.state == .runningForeground }
            let receipt = self.cod.staticTexts["received-image-size"]
            return receipt.exists && receipt.label == "Received image \(expectedSize)"
        }
        let ready = NSPredicate { _, _ in
            inputDelivered() || surfaces.contains { $0.buttons["Allow Once"].exists }
        }
        expectation(for: ready, evaluatedWith: nil)
        waitForExpectations(timeout: 15)
        if !inputDelivered() {
            let allow = surfaces.compactMap { app -> XCUIElement? in
                let button = app.buttons["Allow Once"]
                return button.exists ? button : nil
            }.first
            XCTAssertNotNil(allow, "Expected the native image-sharing permission, not a file picker")
            print("FIRST-RUN SHORTCUT PROMPT: allow sharing this test image with Cod Test")
            allow?.tap()
        }
        XCTAssertTrue(
            cod.wait(for: .runningForeground, timeout: 12), "A Shortcut must launch Cod without manual activation")
    }
}
