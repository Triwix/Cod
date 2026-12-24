import XCTest

/// The Float tab: a tapped picture or tool slides up, ready to float.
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

    func testAToolSlidesUpFloatsAndSwipesAway() {
        launch()
        let tile = cod.buttons["tool-stopwatch"]
        reveal(tile)
        XCTAssertEqual(tile.label, "Stopwatch")
        tile.tap()
        let float = cod.buttons["float-tool"]
        XCTAssertTrue(float.waitForExistence(timeout: 5))
        XCTAssertFalse(cod.buttons["window-shape-wide"].exists, "The preview is the only shape picker")
        capture("Float tab - a tool slid up")
        float.tap()
        // Simulators can't open the window; Cod's answer shows it was asked to.
        let answer = cod.staticTexts["Not available here"]
        XCTAssertTrue(answer.waitForExistence(timeout: 20), cod.debugDescription)
        XCTAssertTrue(answer.isHittable, "The answer shows over the tool, not behind it")
        swipeSheetAway()
        XCTAssertTrue(float.waitForNonExistence(timeout: 5), "A swipe down closes the tool")
        // Recents now lists it, which can move the tile down a row.
        reveal(tile)
    }

    func testEveryToolOpensFromItsTile() {
        launch()
        let titles = [
            "countdown": "Timer", "stopwatch": "Stopwatch", "event": "Countdown To", "pomodoro": "Pomodoro", "clock": "Current Time",
            "worldClock": "World Clock", "text": "Text", "system": "System Monitor", "safari-video": "Safari Video",
        ]
        for name in ["countdown", "stopwatch", "event", "pomodoro", "clock", "worldClock", "text", "system", "safari-video"] {
            let tile = cod.buttons["tool-\(name)"]
            reveal(tile)
            tile.tap()
            XCTAssertTrue(cod.navigationBars[titles[name] ?? ""].waitForExistence(timeout: 5), name)
            if name == "safari-video" { capture("Safari Video - its page") }
            cod.buttons["Close"].tap()
            XCTAssertTrue(tile.waitForExistence(timeout: 5), name)
        }
        reveal(cod.buttons["tool-speedometer"])  // Opening it asks for location.
        capture("Float tab - tools")
    }

    func testRecentsStackTheSameCardsAsTheTools() {
        launch()
        for name in ["countdown", "worldClock", "system", "clock"] {
            let tile = cod.buttons["tool-\(name)"]
            reveal(tile)
            tile.tap()
            XCTAssertTrue(cod.buttons["float-tool"].waitForExistence(timeout: 5), name)
            cod.buttons["float-tool"].tap()
            XCTAssertTrue(cod.staticTexts["Not available here"].waitForExistence(timeout: 10), name)
            cod.buttons["Close"].tap()
            XCTAssertTrue(tile.waitForExistence(timeout: 5), name)
        }
        reveal(cod.buttons["recent-clock"].firstMatch)
        capture("Float tab - recents, more to the right")
        cod.buttons["recent-clock"].firstMatch.swipeLeft()
        capture("Float tab - recents, scrolled")
        cod.tabBars.buttons["Recents"].tap()
        let rows = ["clock", "system"].map { cod.buttons["recents-tool-\($0)"].firstMatch }
        XCTAssertTrue(rows[0].waitForExistence(timeout: 5), cod.debugDescription)
        XCTAssertLessThanOrEqual(rows[0].frame.maxY, rows[1].frame.minY, "Newest first, one under the other")
        XCTAssertGreaterThan(rows[0].frame.height, 60)
        let star = cod.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'star-'")).firstMatch
        XCTAssertGreaterThanOrEqual(star.frame.minX, rows[0].frame.maxX - 1)
        capture("Recents - stacked cards")
        cod.terminate()
        launch(["--large-text-ui-test"])
        cod.tabBars.buttons["Recents"].tap()
        XCTAssertTrue(rows[0].waitForExistence(timeout: 5), cod.debugDescription)
        capture("Recents - largest text")
    }

    func testWithoutProAToolStillOpensForSettingUp() {
        launch(["--free-tier-ui-test"])
        XCTAssertTrue(cod.buttons["home-pro"].exists)
        let tile = cod.buttons["tool-pomodoro"]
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
        for name in ["latest-screenshot", "choose-photo", "choose-file", "open-web-video"] {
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

    func testARecentPictureOpensWithFloatAndCrop() throws {
        launch()
        guard cod.buttons["home-photo-1"].waitForExistence(timeout: 4) else { throw XCTSkip("Needs Full Photos Access") }
        // Latest screenshot, newest, then the second newest above See all. A
        // filled picture must not reach over its neighbors.
        let frames = ["latest-screenshot", "home-photo-1", "home-photo-2", "choose-photo"].map { cod.buttons[$0].frame.insetBy(dx: 1, dy: 1) }
        XCTAssertLessThan(frames[0].maxX, frames[1].minX)
        XCTAssertLessThan(frames[1].maxX, frames[2].minX)
        XCTAssertEqual(frames[2].midX, frames[3].midX, accuracy: 2)
        XCTAssertLessThan(frames[2].maxY, frames[3].minY)
        XCTAssertFalse(cod.buttons["home-photo-3"].exists)
        for (index, frame) in frames.enumerated() {
            XCTAssertFalse(frames.dropFirst(index + 1).contains { $0.intersects(frame) }, "\(frames)")
        }
        capture("Float tab - grid")
        for index in 1...2 {
            let picture = cod.buttons["home-photo-\(index)"]
            let isVideo = picture.label.hasPrefix("Open video")
            picture.tap()
            let crop = cod.buttons[isVideo ? "crop-video-region" : "crop-picture"]
            XCTAssertTrue(crop.waitForExistence(timeout: 20), "\(index)")
            XCTAssertTrue(cod.buttons[isVideo ? "float-video" : "float-picture"].isHittable)
            capture("Float tab - \(isVideo ? "video" : "photo") \(index) opened")
            crop.tap()
            let cancel = cod.buttons["cancel-selection"]
            XCTAssertTrue(cancel.waitForExistence(timeout: 20), "\(index)")
            capture("Float tab - crop \(isVideo ? "video" : "photo") \(index)")
            cancel.tap()
            // A video's crop screen sits over its own page.
            if isVideo { cod.buttons["Close"].tap() }
            XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 5))
        }
        cod.buttons["home-photo-\(try indexOfAPhoto())"].tap()
        XCTAssertTrue(cod.buttons["float-picture"].waitForExistence(timeout: 20))
        cod.buttons["float-picture"].tap()
        XCTAssertTrue(cod.staticTexts["Not available here"].waitForExistence(timeout: 20), cod.debugDescription)
        XCTAssertTrue(cod.navigationBars["Cod"].exists)
    }

    func testAVideoAmongPhotosIsAskedAboutInTheMiddleOfTheScreen() throws {
        launch()
        try choose([true, false])
        let alert = cod.alerts["Videos float one at a time"]
        XCTAssertTrue(alert.waitForExistence(timeout: 20), cod.debugDescription)
        XCTAssertEqual(alert.frame.midX, cod.windows.firstMatch.frame.midX, accuracy: 4)
        capture("Float tab - a video chosen with a photo")
        alert.buttons["Cancel"].tap()
    }

    private func indexOfAPhoto() throws -> Int {
        try XCTUnwrap((1...2).first { cod.buttons["home-photo-\($0)"].label.hasPrefix("Open photo") })
    }

    /// Picks from the library: true for a video, false for a photo.
    private func choose(_ videos: [Bool]) throws {
        cod.buttons["choose-photo"].tap()
        let chooser = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow.photospicker")
        let photos = NSPredicate(format: "label BEGINSWITH 'Photo,'"), movies = NSPredicate(format: "label BEGINSWITH 'Video,'")
        let places = [cod, chooser]
        func place() -> XCUIApplication? {
            places.first { $0.images.matching(photos).count > 1 && (!videos.contains(true) || $0.images.matching(movies).count > 0) }
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in place() != nil }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 25), .completed, chooser.debugDescription)
        let shown = try XCTUnwrap(place())
        var used = [true: 0, false: 0]
        for isVideo in videos {
            shown.images.matching(isVideo ? movies : photos).element(boundBy: used[isVideo] ?? 0)
                .coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).tap()
            used[isVideo, default: 0] += 1
        }
        let add = places.map { $0.buttons["Add"].firstMatch }.first { $0.exists }
        XCTAssertNotNil(add, chooser.debugDescription)
        add?.tap()
        // Apple's picker can ignore the first tap on a new simulator.
        if let add, !add.waitForNonExistence(timeout: 5) { add.tap() }
    }

    func testChoosingSeveralPhotosMakesAnImageSetThatFitsThem() throws {
        launch()
        try choose([false, false])
        XCTAssertTrue(cod.navigationBars["Image Set"].waitForExistence(timeout: 20), cod.debugDescription)
        let shape = cod.descendants(matching: .any).matching(identifier: "window-shape-caption").firstMatch
        XCTAssertEqual(shape.value as? String, "Whole picture, Fit")
        XCTAssertFalse(cod.buttons["window-shape-wide"].exists, "The preview is the only shape picker")
        capture("Float tab - image set, whole pictures")
        let preview = cod.images["Tool preview"]
        preview.swipeLeft()
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in shape.value as? String != "Whole picture, Fit" }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        capture("Float tab - image set, cropped to another shape")
    }

    func testLargestTextKeepsEveryActionReachable() {
        launch(["--launch-ui-test", "--large-text-ui-test"])
        for name in ["choose-photo", "latest-screenshot", "choose-file", "tool-countdown"] {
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

    private func swipeSheetAway() {
        let bar = cod.navigationBars["Stopwatch"]
        bar.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: cod.windows.firstMatch.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.95)))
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
