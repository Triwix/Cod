import Foundation

/// Reads a saved JSON list row by row, so one damaged row can't hide or erase
/// the others. Rows this build can't read are kept and written back unchanged.
struct SavedList<Element: Codable> {
  private(set) var items: [Element] = []
  /// Rows this build can't read, exactly as they were saved.
  private(set) var unreadableRows: [Any] = []
  /// True when the data isn't a JSON list at all.
  private(set) var isUnreadable = false

  init(data: Data?) {
    guard let data else { return }
    if let items = try? JSONDecoder().decode([Element].self, from: data) {
      self.items = items
      return
    }
    guard let rows = try? JSONSerialization.jsonObject(with: data) as? [Any] else {
      isUnreadable = true
      return
    }
    for row in rows {
      if JSONSerialization.isValidJSONObject(row),
        let bytes = try? JSONSerialization.data(withJSONObject: row),
        let item = try? JSONDecoder().decode(Element.self, from: bytes) {
        items.append(item)
      } else {
        unreadableRows.append(row)
      }
    }
  }

  static func encode(_ items: [Element], unreadableRows: [Any]) -> Data? {
    guard let data = try? JSONEncoder().encode(items) else { return nil }
    guard !unreadableRows.isEmpty,
      let rows = try? JSONSerialization.jsonObject(with: data) as? [Any]
    else { return data }
    return try? JSONSerialization.data(withJSONObject: rows + unreadableRows)
  }
}

/// A `SavedList` kept in user defaults. Bytes that aren't a list at all are
/// set aside under a second key before anything new is written.
struct SavedDefaultsList<Element: Codable> {
  private let defaults: UserDefaults
  private let key: String
  private var backupKey: String { key + ".unreadable" }
  private var unreadableRows: [Any]
  let loaded: [Element]

  init(defaults: UserDefaults, key: String) {
    self.defaults = defaults
    self.key = key
    let list = SavedList<Element>(data: defaults.data(forKey: key))
    loaded = list.items
    unreadableRows = list.unreadableRows
    if list.isUnreadable, let bytes = defaults.data(forKey: key) {
      defaults.set(bytes, forKey: backupKey)
    }
  }

  /// False while something saved couldn't be read, so files it may refer to
  /// must not be treated as unused.
  var isComplete: Bool { unreadableRows.isEmpty && defaults.data(forKey: backupKey) == nil }

  func save(_ items: [Element]) {
    // A failed encode leaves the previous list in place.
    guard let data = SavedList<Element>.encode(items, unreadableRows: unreadableRows) else { return }
    defaults.set(data, forKey: key)
  }

  /// For an explicit clear: also forgets what couldn't be read. Keeping
  /// starred items keeps unreadable rows that say they are starred.
  mutating func forgetUnreadable(keepingStarred: Bool) {
    unreadableRows = keepingStarred
      ? unreadableRows.filter { ($0 as? [String: Any])?["starred"] as? Bool == true } : []
    defaults.removeObject(forKey: backupKey)
  }
}
