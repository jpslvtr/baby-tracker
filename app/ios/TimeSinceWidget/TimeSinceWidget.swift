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
    .description("See how long it has been since each thing you track.")
    .supportedFamilies([
      .systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline,
    ])
  }
}

// MARK: Loading

struct TimesEntry: TimelineEntry {
  var date = Date()
  /// Nil until someone signs in to the app.
  let snapshot: TimeSinceSnapshot?
  let choices: ChooseTracked
}

private let refreshInterval: TimeInterval = 30 * 60

/// Recent times come back at once, so a new or edited widget fills in without
/// waiting for the network. Older ones are checked first, since someone else
/// may have added entries while the app was closed.
private func currentSnapshot() async -> TimeSinceSnapshot? {
  guard let saved = TimeSinceStore.snapshot else { return nil }
  guard saved.savedAt.addingTimeInterval(refreshInterval) <= .now,
    let token = TimeSinceStore.refreshToken, let fetcher = EntryFetcher(saved),
    let fresh = try? await fetcher.refreshed(refreshToken: token)
  else { return saved }
  // The app may have saved, signed out or switched families in the meantime.
  let current = TimeSinceStore.snapshot
  guard current?.savedAt == saved.savedAt else { return current }
  TimeSinceStore.snapshot = fresh
  return fresh
}

struct TimesProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> TimesEntry {
    TimesEntry(snapshot: .sample, choices: ChooseTracked())
  }

  func snapshot(for choices: ChooseTracked, in context: Context) async -> TimesEntry {
    TimesEntry(snapshot: TimeSinceStore.snapshot ?? .sample, choices: choices)
  }

  func timeline(for choices: ChooseTracked, in context: Context) async -> Timeline<TimesEntry> {
    let snapshot = await currentSnapshot()
    let due = (snapshot?.savedAt ?? .now).addingTimeInterval(refreshInterval)
    // A failed check leaves an old time, so wait a little before trying again.
    let dates = [Date()] + (snapshot?.changes(after: .now) ?? [])
    return Timeline(
      entries: dates.map { TimesEntry(date: $0, snapshot: snapshot, choices: choices) },
      policy: .after(max(due, .now + 5 * 60)))
  }
}

extension TimeSinceSnapshot {
  static var sample: TimeSinceSnapshot {
    TimeSinceSnapshot(
      familyPath: "", timeZone: TimeZone.current.identifier, dayStartHour: 7, usesEmulator: false,
      savedAt: .now, offered: [.sleep, .pee, .poo, .bottle],
      times: [
        Tracked.pee.rawValue: .now - 2_580, Tracked.poo.rawValue: .now - 11_100,
        Tracked.bottle.rawValue: .now - 6_300,
      ],
      sleeps: [Sleep(start: .now - 9_000, end: .now - 4_320)], vitaminDDays: [])
  }
}

// MARK: What each one says

enum Reading {
  /// Counts up from this moment.
  case since(Date)
  case total(TimeInterval)
  case done(Bool)
  case missing
}

extension TimeSinceSnapshot {
  /// A sleep still open after this long was probably never ended.
  private static let longestOpenSleep: TimeInterval = 24 * 3600

  /// Set while asleep. Two open sleeps are one that both parents logged.
  private func asleepSince(_ now: Date) -> Date? {
    guard let newest = sleeps.first else { return nil }
    let open = sleeps.filter {
      $0.end == nil && now.timeIntervalSince($0.start) < Self.longestOpenSleep
    }
    return open.last?.start ?? (newest.end == nil ? newest.start : nil)
  }

  /// Overlapping sleeps count once.
  private func slept(from: Date, to now: Date) -> TimeInterval {
    var total: TimeInterval = 0
    var countedTo = from
    for sleep in sleeps.sorted(by: { $0.start < $1.start }) {
      let isForgotten = now.timeIntervalSince(sleep.start) >= Self.longestOpenSleep
      let end = min(sleep.end ?? (isForgotten ? sleep.start : now), now)
      let start = max(sleep.start, countedTo)
      guard end > start else { continue }
      total += end.timeIntervalSince(start)
      countedTo = end
    }
    return total
  }

  /// When a new day starts, for sleep and for Vitamin D, so that yesterday's
  /// answers go away on time.
  func changes(after now: Date) -> [Date] {
    let midnight = DateComponents(hour: 0, minute: 0, second: 0)
    let dayStart = DateComponents(hour: dayStartHour, minute: 0, second: 0)
    let dates = [
      calendar.nextDate(after: now, matching: midnight, matchingPolicy: .nextTime),
      calendar.nextDate(after: now, matching: dayStart, matchingPolicy: .nextTime),
      familyCalendar.nextDate(after: now, matching: midnight, matchingPolicy: .nextTime),
    ]
    return Set(dates.compactMap { $0 }).sorted()
  }

  func label(_ tracked: Tracked, at now: Date) -> String {
    switch tracked {
    case .sleep: asleepSince(now) == nil ? "Time Awake" : "Time Asleep"
    case .sleepToday: "Sleep Time (\(dayStartHour % 12 == 0 ? 12 : dayStartHour % 12)\(dayStartHour < 12 ? "am" : "pm")+)"
    default: tracked.choiceLabel
    }
  }

  /// Fits a Lock Screen widget.
  func shortLabel(_ tracked: Tracked, at now: Date) -> String {
    switch tracked {
    case .sleep: asleepSince(now) == nil ? "Awake" : "Asleep"
    case .sleepToday: "Slept"
    case .diaper: "Diaper"
    case .pee: "Pee"
    case .poo: "Poo"
    case .bottle: "Bottle"
    case .breastMilk: "Milk"
    case .formula: "Formula"
    case .solids: "Solids"
    case .pump: "Pump"
    case .vitaminD: "Vit D"
    }
  }

  func reading(_ tracked: Tracked, at now: Date) -> Reading {
    switch tracked {
    case .sleep:
      return (asleepSince(now) ?? sleeps.compactMap(\.end).max()).map { .since($0) } ?? .missing
    case .sleepToday:
      guard
        let dayStart = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: now)
      else { return .missing }
      let total = slept(from: dayStart, to: now)
      let isAsleep = asleepSince(now) != nil
      return isAsleep && now >= dayStart ? .since(now - total) : .total(total)
    case .vitaminD:
      return .done(vitaminDDays.contains(dayName(now)))
    default:
      return times[tracked.rawValue].map { .since($0) } ?? .missing
    }
  }
}

extension Reading {
  private static let month: TimeInterval = 30 * 24 * 3600

  var text: Text {
    switch self {
    // The system shortens months, so long gaps are written out here.
    case .since(let date) where date.timeIntervalSinceNow < -Self.month:
      let formatter = DateComponentsFormatter()
      formatter.unitsStyle = .full
      formatter.allowedUnits = [.month, .day]
      return Text(formatter.string(from: date, to: .now) ?? "")
    // The system keeps this counting without reloading the widget.
    case .since(let date): return Text(date, style: .relative)
    case .total(let seconds):
      return Text(
        Duration.seconds(seconds).formatted(
          .units(allowed: [.hours, .minutes], width: .abbreviated)))
    case .done(let done): return Text(done ? "Given today" : "Not yet today")
    case .missing: return Text("None recently")
    }
  }

  /// For the round Lock Screen widget, such as "2:10:05".
  var compactText: Text {
    switch self {
    case .since(let date) where date.timeIntervalSinceNow < -4 * 24 * 3600:
      return Text("\(Int(-date.timeIntervalSinceNow / (24 * 3600)))d")
    case .since(let date): return Text(date, style: .timer)
    case .total(let seconds):
      return Text(Duration.seconds(seconds).formatted(.time(pattern: .hourMinute)))
    case .done(let done): return Text(Image(systemName: done ? "checkmark" : "xmark"))
    case .missing: return Text("-")
    }
  }
}

// MARK: Views

struct TimesView: View {
  @Environment(\.widgetFamily) private var family
  let entry: TimesEntry

  var body: some View {
    Group {
      if let snapshot = entry.snapshot {
        if let one = entry.choices.one(from: snapshot.offered) {
          reading(one, in: snapshot)
        } else {
          hint("Nothing tracked")
        }
      } else {
        hint("Open Burp Log to start")
      }
    }
    .containerBackground(Color("WidgetBackground"), for: .widget)
  }

  @ViewBuilder
  private func reading(_ one: Tracked, in snapshot: TimeSinceSnapshot) -> some View {
    switch family {
    case .systemMedium:
      GridView(snapshot: snapshot, now: entry.date, shown: entry.choices.several(6, from: snapshot.offered))
    case .accessoryRectangular:
      RowsView(snapshot: snapshot, now: entry.date, shown: entry.choices.several(3, from: snapshot.offered))
    case .accessoryCircular: RoundView(snapshot: snapshot, now: entry.date, tracked: one)
    case .accessoryInline:
      Text("\(snapshot.shortLabel(one, at: entry.date)) \(snapshot.reading(one, at: entry.date).text)")
    default: OneView(snapshot: snapshot, now: entry.date, tracked: one)
    }
  }

  private func hint(_ text: String) -> some View {
    Text(text)
      .font(.system(size: 13))
      .foregroundStyle(.secondary)
      .minimumScaleFactor(0.5)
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

extension Text {
  fileprivate func reading(size: CGFloat, lines: Int = 1) -> some View {
    font(.system(size: size, weight: .semibold))
      .monospacedDigit()
      .lineLimit(lines)
      .minimumScaleFactor(0.6)
  }
}

struct OneView: View {
  let snapshot: TimeSinceSnapshot
  let now: Date
  let tracked: Tracked

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      MicroLabel(text: snapshot.label(tracked, at: now))
      snapshot.reading(tracked, at: now).text.reading(size: 30, lines: 3)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct GridView: View {
  let snapshot: TimeSinceSnapshot
  let now: Date
  let shown: [Tracked]

  var body: some View {
    VStack(spacing: 0) {
      ForEach(Array(stride(from: 0, to: shown.count, by: 2)), id: \.self) { start in
        HStack(spacing: 12) {
          ForEach(start..<min(start + 2, shown.count), id: \.self) { index in
            VStack(alignment: .leading, spacing: 1) {
              MicroLabel(text: snapshot.label(shown[index], at: now))
              snapshot.reading(shown[index], at: now).text.reading(size: 17)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .frame(maxHeight: .infinity)
      }
    }
  }
}

/// The wide Lock Screen widget.
struct RowsView: View {
  let snapshot: TimeSinceSnapshot
  let now: Date
  let shown: [Tracked]

  var body: some View {
    if shown.count == 1 {
      VStack(alignment: .leading, spacing: 2) {
        MicroLabel(text: snapshot.label(shown[0], at: now))
        snapshot.reading(shown[0], at: now).text.reading(size: 20)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      VStack(spacing: 2) {
        ForEach(shown.indices, id: \.self) { index in
          HStack(spacing: 4) {
            Text(snapshot.shortLabel(shown[index], at: now))
              .font(.system(size: 13))
              .fixedSize()
            snapshot.reading(shown[index], at: now).text.reading(size: 13)
              .multilineTextAlignment(.trailing)
              .frame(maxWidth: .infinity, alignment: .trailing)
          }
        }
      }
    }
  }
}

/// The round Lock Screen widget.
struct RoundView: View {
  let snapshot: TimeSinceSnapshot
  let now: Date
  let tracked: Tracked

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      VStack(spacing: 0) {
        Text(snapshot.shortLabel(tracked, at: now))
          .font(.system(size: 10))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        snapshot.reading(tracked, at: now).compactText.reading(size: 14)
          .multilineTextAlignment(.center)
      }
      .padding(.horizontal, 4)
    }
  }
}
