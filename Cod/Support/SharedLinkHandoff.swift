import Foundation

/// A web link shared into Cod's Share extension, waiting for the person to
/// open Cod. Like the image handoff, the extension never opens the app; Cod
/// opens a link by itself once, within a few minutes, when it next becomes
/// active. A link that something newer replaced, or that needs Pro first,
/// waits up to a day for a tap instead.
final class SharedLinkHandoff {
  static let shared = SharedLinkHandoff()
  static let maximumAge: TimeInterval = 300
  static let maximumWait: TimeInterval = 86_400

  struct Link: Equatable {
    let id: String
    let url: URL
    let createdAt: Date
  }

  private struct Record: Codable {
    let url: URL
    let createdAt: Date
    /// True once the link needs a tap to open.
    var deferred: Bool?
  }

  private let container: () -> URL?
  init(container: @escaping () -> URL? = {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "CodAppGroup") as? String,
      group.hasPrefix("group."), !group.contains("$(") else { return nil }
    return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
  }) { self.container = container }

  private var directory: URL? {
    container()?.appendingPathComponent("Shared Link", isDirectory: true)
  }

  /// Each link has its own file, so removing one Cod has read can't remove a
  /// newer one the extension writes at the same moment.
  func store(_ url: URL, now: Date = Date()) throws {
    guard var directory else { throw SharedImageInbox.InboxError.unavailable }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    var excluded = URLResourceValues()
    excluded.isExcludedFromBackup = true
    try? directory.setResourceValues(excluded)
    let older = files()
    try write(Record(url: url, createdAt: now), to: directory.appendingPathComponent(UUID().uuidString + ".json"))
    for file in older { try? FileManager.default.removeItem(at: file) }
  }

  /// The newest link that may still open by itself.
  func pending(now: Date = Date()) -> Link? {
    current(now: now).first { $0.record.deferred != true }.map(\.link)
  }

  /// The newest link that needs a tap to open.
  func waiting(now: Date = Date()) -> Link? {
    current(now: now).first { $0.record.deferred == true }.map(\.link)
  }

  func remove(_ id: String) {
    guard let file = file(for: id) else { return }
    try? FileManager.default.removeItem(at: file)
  }

  func deferOpening(_ id: String) {
    guard let file = file(for: id), let data = try? Data(contentsOf: file),
      var record = try? JSONDecoder().decode(Record.self, from: data), record.deferred != true
    else { return }
    record.deferred = true
    try? write(record, to: file)
  }

  /// Something else was asked for, so a pending link no longer opens itself.
  func deferPending(now: Date = Date()) {
    for entry in current(now: now) where entry.record.deferred != true { deferOpening(entry.link.id) }
  }

  /// The pending link, removed as it's read.
  func claim(now: Date = Date()) -> URL? {
    guard let link = pending(now: now) else { return nil }
    remove(link.id)
    return link.url
  }

  private func file(for id: String) -> URL? {
    guard !id.contains("/") else { return nil }
    return directory?.appendingPathComponent(id)
  }

  private func files() -> [URL] {
    guard let directory else { return [] }
    let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    return (files ?? []).filter { $0.pathExtension == "json" }
  }

  /// Links still worth keeping, newest first. Expired ones are deleted here,
  /// the first time Cod looks after they expire.
  private func current(now: Date) -> [(link: Link, record: Record)] {
    files().compactMap { file -> (link: Link, record: Record)? in
      // Unreadable now (for example before the first unlock) may be readable later.
      guard let data = try? Data(contentsOf: file) else { return nil }
      guard let record = try? JSONDecoder().decode(Record.self, from: data),
        now.timeIntervalSince(record.createdAt) <= (record.deferred == true ? Self.maximumWait : Self.maximumAge)
      else {
        try? FileManager.default.removeItem(at: file)
        return nil
      }
      return (Link(id: file.lastPathComponent, url: record.url, createdAt: record.createdAt), record)
    }
    .sorted { $0.link.createdAt > $1.link.createdAt }
  }

  private func write(_ record: Record, to file: URL) throws {
    try JSONEncoder().encode(record)
      .write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
  }
}

/// Web addresses typed or shared into Cod's web video screen.
enum WebVideoLink {
  /// A web address from typed or shared text: the first http(s) link in it,
  /// or a bare domain such as "youtube.com/watch?v=…". Upgrades http to https.
  static func url(from text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
      let match = detector.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
      let found = match.url, let scheme = found.scheme?.lowercased(), scheme == "http" || scheme == "https"
    {
      return secure(found)
    }
    guard !trimmed.contains(" "), trimmed.contains("."),
      let url = URL(string: "https://" + trimmed), url.host?.contains(".") == true
    else { return nil }
    return url
  }

  /// Text that is nothing but one web link, as video apps share it.
  static func loneLink(in text: String) -> URL? {
    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
      let match = detector.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
      match.range.location == 0, match.range.length == (trimmed as NSString).length,
      let found = match.url, let scheme = found.scheme?.lowercased(), scheme == "http" || scheme == "https"
    else { return nil }
    return secure(found)
  }

  private static func secure(_ url: URL) -> URL {
    guard url.scheme?.lowercased() == "http",
      var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    else { return url }
    components.scheme = "https"
    return components.url ?? url
  }
}
