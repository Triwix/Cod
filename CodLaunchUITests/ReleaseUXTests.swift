import XCTest
import UIKit

final class ReleaseUXTests: XCTestCase {
    private let cod = XCUIApplication(bundleIdentifier: "com.josh.cod.store")

    override func setUpWithError() throws {
        continueAfterFailure = false
        #if !targetEnvironment(simulator)
            throw XCTSkip("Layout/setup tests change preferences only in the disposable simulator.")
        #endif
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDownWithError() throws {
        XCUIDevice.shared.orientation = .portrait
    }

    func testHomeMakesPhotoFloatingAndReadyMadeSetupDiscoverable() {
        cod.launchArguments = ["--show-float-setup"]
        cod.launch()
        XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 8))
        let install = cod.buttons["install-share-shortcut"]
        for _ in 0..<5 where !install.isHittable { cod.swipeUp() }
        XCTAssertTrue(
            install.isHittable, "First-use setup must expose the actual installer, not just manual instructions")
        capture("Float home - ready-made setup")
        let hide = cod.buttons["hide-float-setup"]
        for _ in 0..<3 where !hide.isHittable { cod.swipeUp() }
        hide.tap()
        XCTAssertFalse(install.exists)
        cod.terminate()
        cod.launchArguments = ["--launch-ui-test"]
        cod.launch()
        XCTAssertFalse(install.exists, "Hiding the tip must persist")
        openSetup()
        XCTAssertTrue(
            cod.buttons["install-share-shortcut"].waitForExistence(timeout: 5),
            "The installer remains available after hiding the tip")
        capture("Floating guide - share first")
    }

    /// Every setup option is on the Shortcuts tab; the question mark opens the guide.
    private func openSetup() {
        cod.tabBars.buttons["Shortcuts"].tap()
        let setup = cod.buttons["Set up fast floating"]
        for _ in 0..<10 where !setup.isHittable || setup.frame.maxY > cod.tabBars.firstMatch.frame.minY { cod.swipeUp(velocity: .slow) }
        XCTAssertTrue(setup.isHittable)
        setup.tap()
    }

    func testHomeAndGuideRemainUsableAtLargestTextSize() {
        cod.launchArguments = [
            "--show-float-setup", "--large-text-ui-test",
        ]
        cod.launch()
        capture("Float home - initial accessibility viewport")
        let photo = cod.buttons["choose-photo"]
        // A pending share's retry card can occupy the initial viewport at
        // accessibility sizes. The sectioned List loads lower rows lazily.
        for _ in 0..<8 where !photo.isHittable { cod.swipeUp() }
        XCTAssertTrue(photo.isHittable, cod.debugDescription)
        capture("Float home - accessibility text")
        let install = cod.buttons["install-share-shortcut"]
        for _ in 0..<10 where !install.isHittable { cod.swipeUp() }
        XCTAssertTrue(install.isHittable)
        capture("Float setup - accessibility text")
    }

    func testGuideExplainsBothBackTapFlowsAndTheRequiredScreenshotBinding() {
        cod.launchArguments = ["--launch-ui-test"]
        cod.launch()
        openSetup()
        let crop = cod.staticTexts["Back Tap · crop first"]
        for _ in 0..<16 where !crop.isHittable { cod.swipeUp() }
        XCTAssertTrue(crop.isHittable)
        // The crop-first flow now ships as a signed installer with the binding built in.
        let install = cod.buttons["install-crop-shortcut"]
        for _ in 0..<4 where !install.isHittable { cod.swipeUp() }
        XCTAssertTrue(install.isHittable)
        let assign = cod.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Screenshot and Crop with Cod")).firstMatch
        for _ in 0..<4 where !assign.isHittable { cod.swipeUp() }
        XCTAssertTrue(assign.exists)
        let explanation = cod.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Crop With Cod always opens the editor")).firstMatch
        for _ in 0..<4 where !explanation.isHittable { cod.swipeUp() }
        XCTAssertTrue(explanation.exists)
        capture("24 - Back Tap crop-first setup")
    }

    func testLandscapeAndDarkAppearance() throws {
        cod.launchArguments = ["--show-float-setup", "--dark-ui-test", "--landscape-ui-test"]
        cod.launch()
        XCTAssertTrue(cod.buttons["choose-photo"].waitForExistence(timeout: 8))
        capture("Float home - dark")
        XCUIDevice.shared.orientation = .landscapeLeft
        let landscape = NSPredicate { _, _ in
            // AVKit can add a zero-size utility window ahead of the main one.
            let frame = self.cod.windows.allElementsBoundByIndex.map(\.frame)
                .max(by: { $0.width * $0.height < $1.width * $1.height }) ?? .zero
            return frame.width > frame.height
        }
        let rotated = XCTNSPredicateExpectation(predicate: landscape, object: nil)
        let rotationResult = XCTWaiter.wait(for: [rotated], timeout: 8)
        if rotationResult != .completed {
            capture("Rotation request - retained viewport")
            if UIDevice.current.userInterfaceIdiom == .pad {
                throw XCTSkip("This iPad simulator's windowing mode retained a portrait viewport. Manual window-resize/landscape QA remains required.")
            }
            XCTFail("The iPhone's main window didn't rotate to landscape")
            return
        }
        let install = cod.buttons["install-share-shortcut"]
        let scroll = cod.collectionViews.firstMatch
        for _ in 0..<8 where !install.isHittable {
            // Anchor to the actual landscape scroll view, not a possibly
            // portrait-oriented application-coordinate swipe during rotation.
            scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
                .press(forDuration: 0.1, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)))
        }
        XCTAssertTrue(install.isHittable, cod.debugDescription)
        capture("Float setup - landscape")
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
