import Foundation

/// An entry's stored values, each wrapped with its type.
private typealias Fields = [String: [String: Any]]

/// Reads the newest entries over the web, since the Firebase libraries are too
/// large for a widget's memory limit.
struct EntryFetcher {
  private struct Failure: Error {}

  private let config: [String: Any]
  private let snapshot: TimeSinceSnapshot

  init?(_ snapshot: TimeSinceSnapshot) {
    guard let url = Bundle.main.url(forResource: "GoogleService-Info", withExtension: "plist"),
      let config = NSDictionary(contentsOf: url) as? [String: Any]
    else { return nil }
    self.config = config
    self.snapshot = snapshot
  }

  /// The same snapshot with everything in it checked again.
  func refreshed(refreshToken: String) async throws -> TimeSinceSnapshot {
    let now = Date()
    let token = try await idToken(refreshToken)
    let types = Set(snapshot.offered.compactMap(\.storedType))
    async let givenToday =
      snapshot.offered.contains(.vitaminD)
      ? vitaminDGiven(on: snapshot.dayName(now), token: token) : false
    let entries = try await withThrowingTaskGroup(of: (String, [Fields]).self) { group in
      for type in types {
        group.addTask { (type, try await latest(type, token: token)) }
      }
      return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
    }

    var fresh = snapshot
    fresh.savedAt = now
    fresh.vitaminDDays = try await givenToday ? [snapshot.dayName(now)] : []
    fresh.sleeps = (entries["Sleep"] ?? []).compactMap { sleep in
      time(sleep["startTime"]).map { Sleep(start: $0, end: time(sleep["endTime"])) }
    }
    fresh.times = [:]
    for tracked in snapshot.offered {
      guard let type = tracked.storedType else { continue }
      let newest = entries[type]?.first(where: tracked.matches)
      // One from further back than this looks still counts.
      fresh.times[tracked.rawValue] =
        time(newest?["startTime"]) ?? snapshot.times[tracked.rawValue]
    }
    return fresh
  }

  private func idToken(_ refreshToken: String) async throws -> String {
    guard let key = config["API_KEY"] as? String else { throw Failure() }
    let host =
      snapshot.usesEmulator
      ? "http://localhost:9099/securetoken.googleapis.com" : "https://securetoken.googleapis.com"
    let answer = try await post(
      "\(host)/v1/token?key=\(key)",
      ["grant_type": "refresh_token", "refresh_token": refreshToken])
    guard let token = (answer as? [String: Any])?["id_token"] as? String else { throw Failure() }
    return token
  }

  private func familyAddress() throws -> String {
    guard let project = config["PROJECT_ID"] as? String else { throw Failure() }
    let host = snapshot.usesEmulator ? "http://localhost:8088" : "https://firestore.googleapis.com"
    let family = snapshot.familyPath.isEmpty ? "" : "/\(snapshot.familyPath)"
    return "\(host)/v1/projects/\(project)/databases/(default)/documents\(family)"
  }

  private func vitaminDGiven(on day: String, token: String) async throws -> Bool {
    let (answer, status) = try await send("\(try familyAddress())/vitaminD/\(day)", token: token)
    // Days without a record have no document.
    if status == 404 { return false }
    guard status == 200, let document = answer as? [String: Any] else { throw Failure() }
    return (document["fields"] as? Fields)?["given"]?["booleanValue"] as? Bool ?? false
  }

  private func latest(_ type: String, token: String) async throws -> [Fields] {
    let answer = try await post(
      "\(try familyAddress()):runQuery",
      [
        "structuredQuery": [
          "from": [["collectionId": "entries"]],
          "where": [
            "fieldFilter": [
              "field": ["fieldPath": "type"], "op": "EQUAL", "value": ["stringValue": type],
            ]
          ],
          "orderBy": [["field": ["fieldPath": "startTime"], "direction": "DESCENDING"]],
          // Enough to find each kind of diaper and bottle, and a day of sleep.
          "limit": 30,
        ]
      ], token: token)
    guard let rows = answer as? [[String: Any]] else { throw Failure() }
    return rows.compactMap { ($0["document"] as? [String: Any])?["fields"] as? Fields }
  }

  private func post(_ address: String, _ body: [String: Any], token: String? = nil) async throws
    -> Any
  {
    let (answer, status) = try await send(address, body: body, token: token)
    guard status == 200 else { throw Failure() }
    return answer
  }

  private func send(_ address: String, body: [String: Any]? = nil, token: String?) async throws
    -> (answer: Any, status: Int)
  {
    guard let url = URL(string: address) else { throw Failure() }
    var request = URLRequest(url: url, timeoutInterval: 10)
    request.setValue(config["BUNDLE_ID"] as? String, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
    if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    if let body {
      request.httpMethod = "POST"
      request.setValue("application/json", forHTTPHeaderField: "Content-Type")
      request.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let (data, response) = try await URLSession.shared.data(for: request)
    guard let status = (response as? HTTPURLResponse)?.statusCode else { throw Failure() }
    return (try JSONSerialization.jsonObject(with: data), status)
  }

  private func time(_ field: [String: Any]?) -> Date? {
    guard let text = field?["timestampValue"] as? String else { return nil }
    // The fraction varies in length, which the date parser does not accept.
    let seconds = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    return ISO8601DateFormatter().date(from: seconds)
  }
}

extension Tracked {
  fileprivate var storedType: String? {
    switch self {
    case .sleep, .sleepToday: "Sleep"
    case .diaper, .pee, .poo: "Diaper"
    case .bottle, .breastMilk, .formula: "Feed"
    case .solids: "Solids"
    case .pump: "Pump"
    case .vitaminD: nil
    }
  }

  fileprivate func matches(_ entry: Fields) -> Bool {
    let diaper = entry["diaperType"]?["stringValue"] as? String
    let milk = entry["subType"]?["stringValue"] as? String
    return switch self {
    // A mixed diaper counts as both.
    case .pee: diaper != "Poo"
    case .poo: diaper != "Pee"
    case .breastMilk: milk == "Breast Milk"
    case .formula: milk == "Formula"
    default: true
    }
  }
}
