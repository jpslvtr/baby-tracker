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
  let date = Date()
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
    return Timeline(
      entries: [TimesEntry(snapshot: snapshot, choices: choices)],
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
  private var isAsleep: Bool { sleeps.first.map { $0.end == nil } ?? false }

  func label(_ tracked: Tracked) -> String {
    switch tracked {
    case .sleep: isAsleep ? "Time Asleep" : "Time Awake"
    case .sleepToday: "Sleep Time (\(dayStartHour % 12 == 0 ? 12 : dayStartHour % 12)\(dayStartHour < 12 ? "am" : "pm")+)"
    default: tracked.choiceLabel
    }
  }

  /// Fits a Lock Screen widget.
  func shortLabel(_ tracked: Tracked) -> String {
    switch tracked {
    case .sleep: isAsleep ? "Asleep" : "Awake"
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

  func reading(_ tracked: Tracked) -> Reading {
    switch tracked {
    case .sleep:
      return sleeps.first.map { .since($0.end ?? $0.start) } ?? .missing
    case .sleepToday:
      let now = Date()
      guard
        let dayStart = calendar.date(bySettingHour: dayStartHour, minute: 0, second: 0, of: now)
      else { return .missing }
      let total = sleeps.filter { $0.start >= dayStart }
        .reduce(0) { $0 + ($1.end ?? now).timeIntervalSince($1.start) }
      return isAsleep && total > 0 ? .since(now - total) : .total(total)
    case .vitaminD:
      return .done(vitaminDDays.contains(dayName(.now)))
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
      GridView(snapshot: snapshot, shown: entry.choices.several(6, from: snapshot.offered))
    case .accessoryRectangular:
      RowsView(snapshot: snapshot, shown: entry.choices.several(3, from: snapshot.offered))
    case .accessoryCircular: RoundView(snapshot: snapshot, tracked: one)
    case .accessoryInline:
      Text("\(snapshot.shortLabel(one)) \(snapshot.reading(one).text)")
    default: OneView(snapshot: snapshot, tracked: one)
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
  let tracked: Tracked

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      MicroLabel(text: snapshot.label(tracked))
      snapshot.reading(tracked).text.reading(size: 30, lines: 3)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct GridView: View {
  let snapshot: TimeSinceSnapshot
  let shown: [Tracked]

  var body: some View {
    VStack(spacing: 0) {
      ForEach(Array(stride(from: 0, to: shown.count, by: 2)), id: \.self) { start in
        HStack(spacing: 12) {
          ForEach(start..<min(start + 2, shown.count), id: \.self) { index in
            VStack(alignment: .leading, spacing: 1) {
              MicroLabel(text: snapshot.label(shown[index]))
              snapshot.reading(shown[index]).text.reading(size: 17)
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
  let shown: [Tracked]

  var body: some View {
    if shown.count == 1 {
      VStack(alignment: .leading, spacing: 2) {
        MicroLabel(text: snapshot.label(shown[0]))
        snapshot.reading(shown[0]).text.reading(size: 20)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      VStack(spacing: 2) {
        ForEach(shown.indices, id: \.self) { index in
          HStack(spacing: 4) {
            Text(snapshot.shortLabel(shown[index]))
              .font(.system(size: 13))
              .fixedSize()
            snapshot.reading(shown[index]).text.reading(size: 13)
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
  let tracked: Tracked

  var body: some View {
    ZStack {
      AccessoryWidgetBackground()
      VStack(spacing: 0) {
        Text(snapshot.shortLabel(tracked))
          .font(.system(size: 10))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        snapshot.reading(tracked).compactText.reading(size: 14)
          .multilineTextAlignment(.center)
      }
      .padding(.horizontal, 4)
    }
  }
}
