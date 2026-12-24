import Foundation
import Security

/// One thing the app times. The raw values are what the app sends.
enum Tracked: String, Codable, CaseIterable {
  case sleep, pee, poo, bottle, solids, pump
}

struct TimeSince: Codable {
  var since: Date?
  /// Only for sleep: whether `since` is when it began rather than ended.
  var isOngoing = false
}

/// What the widgets show, and where to look for newer entries.
struct TimeSinceSnapshot: Codable {
  /// Empty for the website's family, which lives at the top of the database.
  var familyPath: String
  var timeZone: String
  var usesEmulator: Bool
  /// In the order the app shows them.
  var tracked: [Tracked]
  var times: [Tracked: TimeSince]
}

/// Shared by the app and its widgets through their app group.
enum TimeSinceStore {
  static let group = "group.com.park.babytracker"
  private static let snapshotKey = "timeSince"
  private static let tokenQuery: [CFString: Any] = [
    kSecClass: kSecClassGenericPassword,
    kSecAttrService: "widgetRefreshToken",
    kSecAttrAccessGroup: group,
  ]

  private static var defaults: UserDefaults? { UserDefaults(suiteName: group) }

  static var snapshot: TimeSinceSnapshot? {
    get {
      defaults?.data(forKey: snapshotKey).flatMap {
        try? JSONDecoder().decode(TimeSinceSnapshot.self, from: $0)
      }
    }
    set {
      defaults?.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: snapshotKey)
    }
  }

  /// Lets the widgets read entries while the app is closed.
  static var refreshToken: String? {
    get {
      var query = tokenQuery
      query[kSecReturnData] = true
      var found: CFTypeRef?
      guard SecItemCopyMatching(query as CFDictionary, &found) == errSecSuccess,
        let data = found as? Data
      else { return nil }
      return String(data: data, encoding: .utf8)
    }
    set {
      SecItemDelete(tokenQuery as CFDictionary)
      guard let newValue else { return }
      var item = tokenQuery
      item[kSecValueData] = Data(newValue.utf8)
      // Widgets also update while the phone is locked.
      item[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      SecItemAdd(item as CFDictionary, nil)
    }
  }
}
