import Foundation

/// Web video pages opened in Cod, newest first, so Recents can open one again
/// in a tap. Kept on this iPhone only, in Cod's own settings.
struct RecentLink: Codable, Identifiable, Equatable {
  var id = UUID()
  var url: URL
  var title: String
  var openedAt = Date()
  var starred: Bool?
  var isStarred: Bool { starred ?? false }

  /// The page title, or the site when the page hasn't named itself.
  var displayTitle: String { title.isEmpty ? (host ?? url.absoluteString) : title }
  var host: String? {
    url.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
  }
}

@MainActor
final class RecentLinks: ObservableObject {
  static let shared = RecentLinks()
  /// Unstarred links kept; starred ones stay until removed.
  static let limit = 20
  private static let key = "cod.recents.webLinks"
  private let defaults: UserDefaults
  @Published private(set) var items: [RecentLink]

  init(defaults: UserDefaults = .standard) {
    self.defaults = defaults
    items = defaults.data(forKey: Self.key)
      .flatMap { try? JSONDecoder().decode([RecentLink].self, from: $0) } ?? []
  }

  /// Opening a page again moves it to the front and keeps its star and title.
  func record(_ url: URL, title: String = "") {
    guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return }
    let existing = items.first { $0.url == url }
    items.removeAll { $0.url == url }
    let name = title.isEmpty ? existing?.title ?? "" : title
    items.insert(RecentLink(url: url, title: name, starred: existing?.starred), at: 0)
    trim()
    persist()
  }

  /// Fills in the page title once the page has loaded.
  func setTitle(_ title: String, for url: URL) {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, let index = items.firstIndex(where: { $0.url == url }),
      items[index].title != trimmed
    else { return }
    items[index].title = String(trimmed.prefix(120))
    persist()
  }

  func toggleStar(_ id: RecentLink.ID) {
    guard let index = items.firstIndex(where: { $0.id == id }) else { return }
    items[index].starred = items[index].isStarred ? nil : true
    trim()
    persist()
  }

  func remove(_ item: RecentLink) {
    items.removeAll { $0.id == item.id }
    persist()
  }

  func clearUnstarred() {
    items.removeAll { !$0.isStarred }
    persist()
  }

  func clear() {
    items.removeAll()
    persist()
  }

  private func trim() {
    var unstarred = 0
    items.removeAll { item in
      guard !item.isStarred else { return false }
      unstarred += 1
      return unstarred > Self.limit
    }
  }

  private func persist() {
    defaults.set(try? JSONEncoder().encode(items), forKey: Self.key)
  }
}
