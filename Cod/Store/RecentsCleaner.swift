import Foundation

/// The one place Recents is cleared, so Settings and the Recents tab always
/// remove the same things.
@MainActor
struct RecentsCleaner {
  let snaps: SnapStore
  var references: SavedReferenceStore = .shared
  var tools: RecentFloats = .shared
  var links: RecentLinks = .shared
  var defaults: UserDefaults = .standard

  var hasAnything: Bool {
    !snaps.snaps.isEmpty || !tools.items.isEmpty || !tools.isComplete || !links.items.isEmpty
      || !references.items.isEmpty || references.loadError != nil || snaps.storageIssue != nil
  }

  /// Removes everything that isn't starred or saved by name.
  func clearRecents(inUse: FloatingToolConfiguration? = nil) {
    snaps.clearHistory()
    tools.clearUnstarred()
    links.clearUnstarred()
    removeImages(inUse: inUse)
  }

  /// Also removes starred items, named cards and presets.
  func deleteEverything(inUse: FloatingToolConfiguration? = nil) throws {
    // This one can fail. Report it before anything else is gone.
    try references.clear()
    snaps.clear()
    tools.clear()
    links.clear()
    defaults.removeObject(forKey: FloatingTextView.unsavedEditKey)
    removeImages(inUse: inUse)
  }

  /// Deletes the pages and photos the removed items used. A set that is
  /// floating now keeps its images until the next launch.
  private func removeImages(inUse: FloatingToolConfiguration?) {
    guard var names = Slideshow.namesInUse(references: references, recents: tools, protectedDataAvailable: true)
    else { return }
    if let inUse { names.formUnion(inUse.slideNames + inUse.documentPages) }
    Slideshow.removeUnused(keeping: names)
  }
}
