import AppIntents
import SwiftUI
import WidgetKit

@main
struct TimeSinceWidgets: WidgetBundle {
  var body: some Widget { TimeSinceWidget() }
}

struct TimeSinceWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: "TimeSince", intent: ChooseTracked.self, provider: TimesProvider()
    ) { TimesView(entry: $0) }
    .configurationDisplayName("Time Since")
    .description("Small shows the one thing you choose. Medium shows everything you track.")
    .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// MARK: Choosing what the small widget shows

/// Offers only what this family tracks.
struct TrackedOptions: DynamicOptionsProvider {
  func results() -> [String] {
    (TimeSinceStore.snapshot?.tracked ?? Tracked.allCases).map(\.choiceLabel)
  }

  func defaultResult() -> String? {
    let labels = results()
    return labels.first { $0 == Tracked.bottle.choiceLabel } ?? labels.first
  }
}

struct ChooseTracked: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Time Since"

  /// A label rather than an AppEnum or AppEntity: iOS 26.5 fails to decode
  /// those here and silently uses the default.
  @Parameter(title: "Show", optionsProvider: TrackedOptions())
  var choice: String?

  /// The medium size shows everything, so it has nothing to choose.
  static var parameterSummary: some ParameterSummary {
    When(widgetFamily: .equalTo, .systemSmall) {
      Summary { \.$choice }
    } otherwise: {
      Summary()
    }
  }

  var tracked: Tracked {
    let label = choice ?? TrackedOptions().defaultResult()
    return Tracked.allCases.first { $0.choiceLabel == label } ?? .bottle
  }
}

// MARK: Loading

struct TimesEntry: TimelineEntry {
  let date = Date()
  /// Nil until someone signs in to the app.
  let snapshot: TimeSinceSnapshot?
  let chosen: Tracked

  static let sample = TimesEntry(
    snapshot: TimeSinceSnapshot(
      familyPath: "", timeZone: TimeZone.current.identifier, usesEmulator: false,
      tracked: [.sleep, .pee, .poo, .bottle],
      times: [
        .sleep: TimeSince(since: .now - 4_320), .pee: TimeSince(since: .now - 2_580),
        .poo: TimeSince(since: .now - 11_100), .bottle: TimeSince(since: .now - 6_300),
      ]),
    chosen: .bottle)
}

/// The app updates the widgets when it is open. This catches entries that
/// someone else added while it was closed.
private func freshSnapshot() async -> TimeSinceSnapshot? {
  guard let saved = TimeSinceStore.snapshot else { return nil }
  guard let token = TimeSinceStore.refreshToken, let fetcher = EntryFetcher(saved),
    let times = try? await fetcher.latestTimes(refreshToken: token)
  else { return saved }
  // The app may have signed out or switched families in the meantime.
  guard var current = TimeSinceStore.snapshot, current.familyPath == saved.familyPath else {
    return TimeSinceStore.snapshot
  }
  current.times.merge(times) { $1 }
  return current
}

private let refreshInterval: TimeInterval = 30 * 60

struct TimesProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> TimesEntry { .sample }

  func snapshot(for intent: ChooseTracked, in context: Context) async -> TimesEntry {
    guard let saved = TimeSinceStore.snapshot else { return .sample }
    return TimesEntry(snapshot: saved, chosen: intent.tracked)
  }

  func timeline(for intent: ChooseTracked, in context: Context) async -> Timeline<TimesEntry> {
    Timeline(
      entries: [TimesEntry(snapshot: await freshSnapshot(), chosen: intent.tracked)],
      policy: .after(.now + refreshInterval))
  }
}

// MARK: Views

extension Tracked {
  var choiceLabel: String { self == .sleep ? "Time Awake or Asleep" : label(isOngoing: false) }

  func label(isOngoing: Bool) -> String {
    switch self {
    case .sleep: isOngoing ? "Time Asleep" : "Time Awake"
    case .pee: "Last Pee"
    case .poo: "Last Poo"
    case .bottle: "Last Bottle"
    case .solids: "Last Solids"
    case .pump: "Last Pump"
    }
  }
}

struct MicroLabel: View {
  let text: String

  var body: some View {
    Text(text)
      .textCase(.uppercase)
      .font(.system(size: 10, weight: .medium))
      .kerning(0.6)
      .foregroundStyle(.secondary)
      .lineLimit(1)
      .minimumScaleFactor(0.8)
  }
}

struct SinceText: View {
  let since: Date?
  let size: CGFloat
  var missing = "None yet"

  var body: some View {
    Group {
      // The system keeps this counting without reloading the widget.
      if let since { Text(since, style: .relative) } else { Text(missing) }
    }
    .font(.system(size: size, weight: .semibold))
    .monospacedDigit()
    .minimumScaleFactor(0.6)
  }
}

struct SignInHint: View {
  var body: some View {
    Text("Open Baby Tracker to sign in.")
      .font(.system(size: 13))
      .foregroundStyle(.secondary)
      .containerBackground(Color("WidgetBackground"), for: .widget)
  }
}

struct TimesView: View {
  @Environment(\.widgetFamily) private var family
  let entry: TimesEntry

  var body: some View {
    if family == .systemSmall { OneView(entry: entry) } else { AllView(entry: entry) }
  }
}

struct OneView: View {
  let entry: TimesEntry

  var body: some View {
    if let snapshot = entry.snapshot {
      let time = snapshot.times[entry.chosen] ?? TimeSince()
      VStack(alignment: .leading, spacing: 6) {
        MicroLabel(text: entry.chosen.label(isOngoing: time.isOngoing))
        SinceText(
          since: time.since, size: 26,
          missing: snapshot.tracked.contains(entry.chosen) ? "None yet" : "Not tracked"
        ).lineLimit(2)
        Spacer(minLength: 0)
        if let since = time.since {
          Text("Since \(since.formatted(style(snapshot)))")
            .font(.system(size: 12))
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      .containerBackground(Color("WidgetBackground"), for: .widget)
    } else {
      SignInHint()
    }
  }

  private func style(_ snapshot: TimeSinceSnapshot) -> Date.FormatStyle {
    var style = Date.FormatStyle(date: .omitted, time: .shortened)
    style.timeZone = TimeZone(identifier: snapshot.timeZone) ?? .current
    return style
  }
}

struct AllView: View {
  let entry: TimesEntry

  var body: some View {
    if let snapshot = entry.snapshot {
      let rows = stride(from: 0, to: snapshot.tracked.count, by: 2).map {
        Array(snapshot.tracked[$0..<min($0 + 2, snapshot.tracked.count)])
      }
      VStack(spacing: 0) {
        ForEach(rows, id: \.self) { row in
          HStack(spacing: 12) {
            ForEach(row, id: \.self) { tracked in
              let time = snapshot.times[tracked] ?? TimeSince()
              VStack(alignment: .leading, spacing: 1) {
                MicroLabel(text: tracked.label(isOngoing: time.isOngoing))
                SinceText(since: time.since, size: 17).lineLimit(1)
              }
              .frame(maxWidth: .infinity, alignment: .leading)
            }
          }
          .frame(maxHeight: .infinity)
        }
      }
      .containerBackground(Color("WidgetBackground"), for: .widget)
    } else {
      SignInHint()
    }
  }
}
