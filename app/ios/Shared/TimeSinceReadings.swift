import Foundation

enum Reading: Equatable {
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
  func asleepSince(_ now: Date) -> Date? {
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
