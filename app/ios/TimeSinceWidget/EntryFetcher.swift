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

  func latestTimes(refreshToken: String) async throws -> [Tracked: TimeSince] {
    let token = try await idToken(refreshToken)
    let types = Set(snapshot.tracked.map(\.storedType))
    let entries = try await withThrowingTaskGroup(of: (String, [Fields]).self) { group in
      for type in types {
        group.addTask { (type, try await latest(type, token: token)) }
      }
      return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
    }
    return Dictionary(
      uniqueKeysWithValues: snapshot.tracked.map {
        ($0, $0.latest(in: entries[$0.storedType] ?? []))
      })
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

  private func latest(_ type: String, token: String) async throws -> [Fields] {
    guard let project = config["PROJECT_ID"] as? String else { throw Failure() }
    let host = snapshot.usesEmulator ? "http://localhost:8088" : "https://firestore.googleapis.com"
    let family = snapshot.familyPath.isEmpty ? "" : "/\(snapshot.familyPath)"
    let answer = try await post(
      "\(host)/v1/projects/\(project)/databases/(default)/documents\(family):runQuery",
      [
        "structuredQuery": [
          "from": [["collectionId": "entries"]],
          "where": [
            "fieldFilter": [
              "field": ["fieldPath": "type"], "op": "EQUAL", "value": ["stringValue": type],
            ]
          ],
          "orderBy": [["field": ["fieldPath": "startTime"], "direction": "DESCENDING"]],
          // Enough diapers to include both a pee and a poo.
          "limit": type == "Diaper" ? 30 : 1,
        ]
      ], token: token)
    guard let rows = answer as? [[String: Any]] else { throw Failure() }
    return rows.compactMap { ($0["document"] as? [String: Any])?["fields"] as? Fields }
  }

  private func post(_ address: String, _ body: [String: Any], token: String? = nil) async throws
    -> Any
  {
    guard let url = URL(string: address) else { throw Failure() }
    var request = URLRequest(url: url, timeoutInterval: 10)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.setValue(config["BUNDLE_ID"] as? String, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
    if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    request.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, response) = try await URLSession.shared.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure() }
    return try JSONSerialization.jsonObject(with: data)
  }
}

extension Tracked {
  fileprivate var storedType: String {
    switch self {
    case .sleep: "Sleep"
    case .pee, .poo: "Diaper"
    case .bottle: "Feed"
    case .solids: "Solids"
    case .pump: "Pump"
    }
  }

  /// Matches what the app shows. `entries` are newest first.
  fileprivate func latest(in entries: [Fields]) -> TimeSince {
    switch self {
    case .pee, .poo:
      let other = self == .pee ? "Poo" : "Pee"
      let entry = entries.first { $0["diaperType"]?["stringValue"] as? String != other }
      return TimeSince(since: time(entry?["startTime"]))
    case .sleep:
      let end = time(entries.first?["endTime"])
      return TimeSince(
        since: end ?? time(entries.first?["startTime"]),
        isOngoing: !entries.isEmpty && end == nil)
    case .bottle, .solids, .pump:
      return TimeSince(since: time(entries.first?["startTime"]))
    }
  }

  private func time(_ field: [String: Any]?) -> Date? {
    guard let text = field?["timestampValue"] as? String else { return nil }
    // The fraction varies in length, which the date parser does not accept.
    let seconds = text.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
    return ISO8601DateFormatter().date(from: seconds)
  }
}
