import Foundation
import Security

/// Everything a widget can show. The names match Tracked in Dart.
enum Tracked: String, Codable, CaseIterable {
  case sleep, sleepToday, diaper, pee, poo, bottle, breastMilk, formula, solids, pump, vitaminD
}

struct Sleep: Codable {
  var start: Date
  /// Nil while the baby is still asleep.
  var end: Date?
}

/// What the widgets show, and where to look for newer entries. The app sends
/// this as JSON.
struct TimeSinceSnapshot: Codable {
  /// Empty for the website's family, which lives at the top of the database.
  var familyPath: String
  var timeZone: String
  /// Decides which day a Vitamin D drop belongs to. Missing from times saved by
  /// older versions of the app.
  var familyTimeZone: String?
  var dayStartHour: Int
  var usesEmulator: Bool
  /// When everything below was last known to be current.
  var savedAt: Date
  /// What this family tracks, in the order the app shows it.
  var offered: [Tracked]
  /// When each last happened, by `Tracked` name.
  var times: [String: Date]
  /// Newest first.
  var sleeps: [Sleep]
  /// Recent days it was given, such as "2026-12-24".
  var vitaminDDays: [String]
}

extension TimeSinceSnapshot {
  init(json: Data) throws {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .millisecondsSince1970
    self = try decoder.decode(Self.self, from: json)
  }

  func json() throws -> Data {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .millisecondsSince1970
    return try encoder.encode(self)
  }

  var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: timeZone) ?? .current
    return calendar
  }

  var familyCalendar: Calendar {
    var family = calendar
    if let zone = familyTimeZone.flatMap(TimeZone.init(identifier:)) { family.timeZone = zone }
    return family
  }

  /// Such as "2026-12-24", in the family's zone.
  func dayName(_ date: Date) -> String {
    let day = familyCalendar.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", day.year!, day.month!, day.day!)
  }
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
    get { defaults?.data(forKey: snapshotKey).flatMap { try? TimeSinceSnapshot(json: $0) } }
    set { defaults?.set(try? newValue?.json(), forKey: snapshotKey) }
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
