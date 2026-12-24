import UIKit
import XCTest

@testable import Cod

final class Release18Tests: XCTestCase {
  func testIntroductionCompletionPersistsWithoutChangingPermissionsOrPreferences() {
    let suite = "Cod.Introduction.\(UUID())"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = AppSettings(defaults: defaults)
    XCTAssertFalse(settings.hasCompletedIntroduction)
    XCTAssertFalse(settings.saveToDedicatedAlbum)
    let notifications = settings.useFloatNotification
    XCTAssertFalse(settings.hasOfferedIntroduction, "It opens by itself once")
    settings.hasOfferedIntroduction = true
    settings.hasCompletedIntroduction = true
    let restored = AppSettings(defaults: defaults)
    XCTAssertTrue(restored.hasCompletedIntroduction)
    XCTAssertTrue(restored.hasOfferedIntroduction)
    XCTAssertEqual(restored.useFloatNotification, notifications)
    XCTAssertFalse(restored.saveToDedicatedAlbum)
    XCTAssertFalse(
      restored.hasDismissedFloatSetupTip, "A tour doesn't claim a Shortcut is installed")
  }

  func testTheGuideIsFiveShortPagesThatStillTeachEverything() {
    XCTAssertEqual(IntroPage.allCases, [.keep, .steps, .everything, .anywhere, .pro])
    XCTAssertEqual(IntroPage.pro.next, .pro)
    let taught = IntroPage.allCases.map { $0.detail + " " + $0.pictureLabel }.joined(separator: " ").lowercased()
    for word in [
      "crop", "photos", "video", "document", "pdf", "gif", "recents", "teleprompter", "safari", "back tap", "siri",
      "action button", "control center", "widget", "automation", "pro",
    ] { XCTAssertTrue(taught.contains(word), word) }
    for feature in ProFeature.allCases { XCTAssertTrue(IntroPage.pro.pictureLabel.contains(feature.title), feature.title) }
    for name in ["BackTapPhone", "ExampleScreenshot", "ExampleLake", "ExampleKoi", "ExampleDunes"] { XCTAssertNotNil(UIImage(named: name), name) }
  }

  func testTheGuideOffersProWithItsRealPriceAndTrial() {
    let week = TrialLength(value: 1, unit: .week)
    XCTAssertEqual(ProCopy.offerButton(trial: week), "Try Pro Free for 7 Days")
    XCTAssertEqual(ProCopy.offerButton(trial: nil), "Get Cod Pro")
    let offer = ProCopy.offer(yearly: "$11.99", trial: week)
    XCTAssertTrue(offer.contains("free for 7 days, then $11.99 a year until you cancel"), offer)
    XCTAssertFalse(ProCopy.offer(yearly: "$11.99", trial: nil).contains("free"))
    XCTAssertFalse(ProCopy.offer(yearly: nil, trial: week).contains("free"), "No trial is promised without a price")
  }

  func testRecentCardsKeepTheShapeThatFloated() {
    let wide = RecentCard.size(of: .init(width: 960, height: 540), width: 136)
    XCTAssertEqual(wide.width, 136, accuracy: 0.01); XCTAssertEqual(wide.height, 76.5, accuracy: 0.01)
    for shape in [CGSize(width: 675, height: 1200), .init(width: 900, height: 240), .init(width: 680, height: 680)] {
      let card = RecentCard.size(of: shape, width: 136)
      XCTAssertEqual(card.width / card.height, shape.width / shape.height, accuracy: 0.01)
      XCTAssertLessThanOrEqual(card.width, 136.01); XCTAssertLessThanOrEqual(card.height, 109)
    }
    XCTAssertGreaterThan(RecentCard.size(of: .init(width: 4000, height: 40), width: 136).height, 30)
    XCTAssertEqual(RecentCard.size(of: .zero, width: 136).height, 76.5, accuracy: 0.01)
  }

  @MainActor func testRecentToolsShowTheirWindow() async {
    for kind in [FloatingToolKind.stopwatch, .countdown, .clock, .pomodoro, .worldClock, .system, .speedometer] {
      let image = await ToolThumbnail.picture(of: .init(kind: kind), isDark: true)
      XCTAssertNotNil(image, kind.title)
      XCTAssertLessThanOrEqual(max(image?.size.width ?? 999, image?.size.height ?? 999), 421, kind.title)
    }
    let missing = await ToolThumbnail.picture(of: .init(kind: .document), isDark: false)
    XCTAssertNil(missing, "Without stored pages the icon stays")
  }

  func testShortcutIdeasNameEveryAction() {
    XCTAssertEqual(ShortcutIdeasView.actions.count, 13)
    let titles: [LocalizedStringResource] = [
      FloatWithCodIntent.title, CropWithCodIntent.title, FloatLatestScreenshotIntent.title, CropLatestScreenshotIntent.title,
      FloatTimerWithCodIntent.title, FloatToolWithCodIntent.title, FloatTextWithCodIntent.title, FloatVideoWithCodIntent.title,
      OpenVideoLinkWithCodIntent.title, FloatPDFPageWithCodIntent.title, OpenDocumentWithCodIntent.title,
      FloatSavedReferenceIntent.title, StopFloatingIntent.title,
    ]
    XCTAssertEqual(titles.map { String(localized: $0) }, ShortcutIdeasView.actions)
  }

  func testCancelledImportCannotDeliverOrClearANewerImport() {
    var state = MediaImportState()
    let first = state.begin()
    state.cancel()
    XCTAssertFalse(state.isLoading)
    XCTAssertFalse(state.accepts(first))
    let second = state.begin()
    state.fail(VisualFileImport.ImportError.unavailable, for: first)
    state.finish(first)
    XCTAssertTrue(state.accepts(second))
    XCTAssertNil(state.failure)
    state.finish(second)
    XCTAssertFalse(state.isLoading)
  }

  func testNewSelectionInvalidatesOldResultAndClearsOldFailure() {
    var state = MediaImportState()
    let first = state.begin()
    state.fail(VisualFileImport.ImportError.unreadableImage, for: first)
    state.finish(first)
    XCTAssertNotNil(state.failure)
    let second = state.begin()
    XCTAssertNil(state.failure)
    XCTAssertFalse(state.accepts(first))
    XCTAssertTrue(state.accepts(second))
  }

  func testImportFailureStaysAfterLoadingUntilExplicitlyDismissed() {
    var state = MediaImportState()
    let request = state.begin()
    state.fail(VisualFileImport.ImportError.unavailable, for: request)
    state.finish(request)
    XCTAssertFalse(state.isLoading)
    XCTAssertTrue(state.failure?.contains("downloading") == true)
    state.dismissFailure()
    XCTAssertNil(state.failure)
  }

  func testPickerAndTaskCancellationAreNotFailures() {
    for error in [
      CancellationError() as Error,
      NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError),
      NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled),
    ] {
      XCTAssertNil(ImportRecovery.message(for: error))
      var state = MediaImportState()
      state.report(error)
      XCTAssertNil(state.failure)
    }
  }

  func testMissingFileAccessAndCloudErrorsExplainRecovery() {
    XCTAssertTrue(
      ImportRecovery.message(
        for: NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError))?.contains(
          "Choose it again") == true)
    XCTAssertTrue(
      ImportRecovery.message(
        for: NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError))?.contains(
          "current location") == true)
    XCTAssertTrue(
      ImportRecovery.message(for: NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))?
        .contains("let it download") == true)
    XCTAssertEqual(
      ImportRecovery.message(for: PDFReferenceError.locked),
      PDFReferenceError.locked.localizedDescription)
  }

  func testMissingCorruptAndOversizedImagesHaveDistinctErrors() {
    XCTAssertThrowsError(try VisualFileImport.image(from: nil)) { error in
      XCTAssertEqual(error as? VisualFileImport.ImportError, .unavailable)
    }
    for data in [Data(), Data("not an image".utf8)] {
      XCTAssertThrowsError(try VisualFileImport.image(from: data)) { error in
        XCTAssertEqual(error as? VisualFileImport.ImportError, .unreadableImage)
      }
    }
    XCTAssertThrowsError(
      try VisualFileImport.image(from: Data(count: VisualFileImport.maximumImageBytes + 1))
    ) { error in
      XCTAssertEqual(error as? VisualFileImport.ImportError, .imageTooLarge)
    }
  }

  @MainActor func testFileImportRejectsDirectoriesAndUnsupportedFilesWithoutDeletingThem()
    async throws
  {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    // Text files are supported since build 36; an archive isn't.
    let text = folder.appendingPathComponent("reference.zip")
    try Data("Reference".utf8).write(to: text)
    for url in [folder, text, URL(string: "https://example.com/photo.png")!] {
      do {
        _ = try await VisualFileImport.open(url)
        XCTFail("Unsupported input accepted")
      } catch { XCTAssertEqual(error as? VisualFileImport.ImportError, .unsupported) }
    }
    XCTAssertEqual(try String(contentsOf: text), "Reference")
  }

  @MainActor func testCorruptPDFAndImageFailThenValidImageImportsWithoutChangingOriginal()
    async throws
  {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    for ext in ["pdf", "png"] {
      let url = folder.appendingPathComponent("bad.\(ext)")
      let original = Data("broken content".utf8)
      try original.write(to: url)
      do {
        _ = try await VisualFileImport.open(url)
        XCTFail("Corrupt file accepted")
      } catch {}
      XCTAssertEqual(try Data(contentsOf: url), original)
    }
    let url = folder.appendingPathComponent("valid.png")
    let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20)).image { context in
      UIColor.orange.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
    }
    let data = try XCTUnwrap(image.pngData())
    try data.write(to: url)
    guard case .image(let imported) = try await VisualFileImport.open(url) else {
      return XCTFail("Not an image")
    }
    XCTAssertGreaterThan(imported.size.width, 0)
    XCTAssertEqual(try Data(contentsOf: url), data)
  }

  func testInvalidVideoImportLeavesSourceAndNoPartialCopy() async throws {
    let folder = try temporaryFolder()
    defer { try? FileManager.default.removeItem(at: folder) }
    let url = folder.appendingPathComponent("broken.mov")
    let data = Data("not a video".utf8)
    try data.write(to: url)
    let imports = FileManager.default.temporaryDirectory.appendingPathComponent("CodVideoImports")
    let before = (try? FileManager.default.contentsOfDirectory(atPath: imports.path)) ?? []
    do {
      _ = try await VideoReference.copy(from: url)
      XCTFail("Invalid video accepted")
    } catch {}
    XCTAssertEqual(try Data(contentsOf: url), data)
    let after = (try? FileManager.default.contentsOfDirectory(atPath: imports.path)) ?? []
    XCTAssertEqual(Set(before), Set(after))
  }

  @MainActor func testExplicitInputsInvalidateEarlierDocumentWorkWithoutRequiringSetup() {
    let coordinator = CaptureCoordinator()
    let first = coordinator.explicitInputID
    coordinator.prioritizeExplicitInput()
    let second = coordinator.explicitInputID
    XCTAssertNotEqual(first, second)
    coordinator.prioritizeExplicitInput()
    XCTAssertNotEqual(second, coordinator.explicitInputID)
  }

  private func temporaryFolder() throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(
      "CodRelease18-\(UUID())")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder
  }
}
