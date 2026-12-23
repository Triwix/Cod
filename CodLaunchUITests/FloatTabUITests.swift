import XCTest

/// The Float tab: tap a picture or tool to float it, or its smaller button to
/// change it first.
final class FloatTabUITests: XCTestCase {
    private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")

    override func setUpWithError() throws {
        #if !targetEnvironment(simulator)
        throw XCTSkip("Float tab checks change settings only in a disposable simulator.")
        #endif
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        cod.terminate()
        cod.launchArguments = ["--launch-ui-test"]
        cod.launch()
        cod.terminate()
    }

    func testTappingAToolFloatsItAndItsSettingsButtonOpensTheEditor() {
        launch()
        let tile = cod.buttons["float-tool-stopwatch"]
        reveal(tile)
        XCTAssertEqual(tile.label, "Float Stopwatch")
        tile.tap()
        // Simulators can't open the window; Cod's answer shows it was asked to.
        let answered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            self.cod.staticTexts["Not available here"].exists || self.cod.staticTexts["Floating"].exists
                || self.cod.buttons["now-floating"].exists
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [answered], timeout: 20), .completed, cod.debugDescription)
        XCTAssertTrue(cod.navigationBars["Cod"].exists, "Floating doesn't leave the Float tab")
        capture("Float tab - a tool floated from its tile")
        let settings = cod.buttons["tool-stopwatch"]
        reveal(settings)
        XCTAssertGreaterThanOrEqual(settings.frame.height, 43.9)  // Frames can come back as 43.999…
        settings.tap()
        XCTAssertTrue(cod.navigationBars["Stopwatch"].waitForExistence(timeout: 5))
    }

    func testEveryToolKeepsATileAndAnEditor() {
        launch()
        for name in ["countdown", "stopwatch", "event", "pomodoro", "clock", "worldClock", "text", "system", "speedometer"] {
            let tile = cod.buttons["float-tool-\(name)"]
            reveal(tile)
            XCTAssertTrue(cod.buttons["tool-\(name)"].exists, name)
        }
        reveal(cod.buttons["tool-safari-video"])
        capture("Float tab - tools")
        cod.buttons["tool-safari-video"].tap()
        XCTAssertTrue(cod.navigationBars["Web Video"].waitForExistence(timeout: 5))
    }

    func testWithoutProTappingAToolOpensItsEditorInsteadOfAPriceScreen() {
        launch(["--free-tier-ui-test"])
        XCTAssertTrue(cod.buttons["home-pro"].exists)
        let tile = cod.buttons["float-tool-pomodoro"]
        reveal(tile)
        XCTAssertEqual(tile.value as? String, "Pro")
        tile.tap()
        XCTAssertTrue(cod.navigationBars["Pomodoro"].waitForExistence(timeout: 5))
        XCTAssertFalse(cod.staticTexts["pro-subtitle"].exists)
    }

    func testSwitchingOffMyPhotosShowsExamplesAndKeepsEveryButton() {
        launch()
        let own = cod.buttons["home-photo-1"]
        let couldShowOwn = own.waitForExistence(timeout: 4)
        capture("Float tab - own pictures")
        setOwnPhotos(false)
        XCTAssertFalse(own.waitForExistence(timeout: 2), "The person's own pictures leave the screen")
        XCTAssertFalse(cod.buttons["allow-home-photos"].exists, "Switched off means not asked again")
        for name in ["float-latest-screenshot", "crop-latest-screenshot", "choose-photo", "crop-photo", "choose-file", "open-web-video"] {
            XCTAssertTrue(cod.buttons[name].isHittable, name)
        }
        capture("Float tab - example pictures")
        setOwnPhotos(true)
        if couldShowOwn {
            XCTAssertTrue(own.waitForExistence(timeout: 5))
        } else {
            XCTAssertTrue(cod.buttons["allow-home-photos"].waitForExistence(timeout: 5))
        }
    }

    func testEachRecentPictureHasItsOwnCropButton() throws {
        launch()
        guard cod.buttons["home-photo-1"].waitForExistence(timeout: 4) else { throw XCTSkip("Needs Full Photos Access") }
        let largest = cod.buttons["home-photo-1"].frame
        XCTAssertGreaterThan(cod.buttons["choose-photo"].frame.minX, largest.maxX)
        for index in 1...3 {
            let picture = cod.buttons["home-photo-\(index)"], crop = cod.buttons["crop-home-photo-\(index)"]
            XCTAssertTrue(picture.isHittable && crop.isHittable, "\(index)")
            XCTAssertTrue(picture.frame.insetBy(dx: -2, dy: -2).contains(crop.frame), "\(index)")
            XCTAssertGreaterThan(crop.frame.width, 43.9); XCTAssertGreaterThan(crop.frame.height, 43.9)
            if index > 1 { XCTAssertLessThan(picture.frame.width, largest.width) }
        }
        capture("Float tab - grid")
        // A filled picture must not reach over its neighbors.
        let frames = (1...3).map { cod.buttons["home-photo-\($0)"].frame.insetBy(dx: 1, dy: 1) } + [cod.buttons["choose-photo"].frame]
        for (index, frame) in frames.enumerated() {
            XCTAssertFalse(frames.dropFirst(index + 1).contains { $0.intersects(frame) }, "\(frames)")
        }
        for index in 1...3 {
            let isVideo = cod.buttons["crop-home-photo-\(index)"].label.hasPrefix("Crop video")
            cod.buttons["crop-home-photo-\(index)"].tap()
            let cancel = cod.buttons["cancel-selection"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 20), "\(index)")
            capture("Float tab - crop \(isVideo ? "video" : "photo") \(index)")
            cancel.tap()
            if isVideo {
                // A video's crop screen sits over its own page.
                XCTAssertTrue(cod.buttons["float-video"].waitForExistence(timeout: 5))
                cod.buttons["Close"].tap()
            }
            XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 5))
        }
    }

    func testChoosingSeveralPhotosMakesAnImageSet() {
        launch()
        cod.buttons["choose-photo"].tap()
        let chooser = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow.photospicker")
        let photos = NSPredicate(format: "label BEGINSWITH 'Photo,'")
        let places = [cod, chooser]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            places.contains { $0.images.matching(photos).count > 1 }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed, chooser.debugDescription)
        guard let place = places.first(where: { $0.images.matching(photos).count > 1 }) else { return }
        for index in 0..<2 {
            place.images.matching(photos).element(boundBy: index).coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap()
        }
        capture("Float tab - choosing two photos")
        let add = places.map { $0.buttons["Add"].firstMatch }.first { $0.exists }
        XCTAssertNotNil(add, chooser.debugDescription)
        add?.tap()
        // Apple's picker can ignore the first tap on a new simulator.
        if let add, !add.waitForNonExistence(timeout: 5) { add.tap() }
        XCTAssertTrue(cod.navigationBars["Image Set"].waitForExistence(timeout: 20), cod.debugDescription)
        XCTAssertTrue(cod.sliders["slide-interval"].exists || cod.switches["slides-start-paused"].exists)
        capture("Float tab - image set from two photos")
    }

    func testLargestTextKeepsEveryActionReachable() {
        launch(["--launch-ui-test", "--large-text-ui-test"])
        for name in ["float-latest-screenshot", "choose-photo", "choose-file", "float-tool-countdown", "tool-countdown"] {
            reveal(cod.buttons[name])
        }
        capture("Float tab - largest text")
    }

    private func launch(_ arguments: [String] = ["--launch-ui-test"]) {
        cod.terminate()
        cod.launchArguments = arguments
        cod.launch()
        XCTAssertTrue(cod.navigationBars["Cod"].waitForExistence(timeout: 8))
        // A newly added screenshot is offered once on launch.
        let offer = cod.buttons["cancel-selection"]
        if offer.waitForExistence(timeout: 2) { offer.tap() }
    }

    private func setOwnPhotos(_ on: Bool) {
        cod.tabBars.buttons["Settings"].tap()
        let toggle = cod.switches["show-own-photos"]
        reveal(toggle)
        if (toggle.value as? String == "1") != on {
            toggle.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        }
        XCTAssertEqual(toggle.value as? String, on ? "1" : "0")
        cod.tabBars.buttons["Float"].tap()
    }

    private func reveal(_ element: XCUIElement) {
        let list = cod.collectionViews.firstMatch
        // The list scrolls under the tab bar, which would take the tap.
        let bar = cod.tabBars.firstMatch
        let limit = bar.exists ? bar.frame.minY : .infinity
        for _ in 0..<14 where !(element.exists && element.isHittable && element.frame.midY < limit) {
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.7))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.35))
            from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element)")
    }

    private func capture(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways; add(shot)
    }
}
