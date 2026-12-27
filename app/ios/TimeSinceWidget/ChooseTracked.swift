import AppIntents
import WidgetKit

/// What someone picked under Edit Widget. Choices are stored as labels rather
/// than an AppEnum or AppEntity: iOS 26.5 fails to decode those here and
/// silently uses the default.
struct ChooseTracked: WidgetConfigurationIntent {
  static let title: LocalizedStringResource = "Time Since"

  @Parameter(title: "Show", optionsProvider: OneOption())
  var choice: String?

  @Parameter(title: "First", optionsProvider: FirstOption())
  var first: String?
  @Parameter(title: "Second", optionsProvider: SecondOption())
  var second: String?
  @Parameter(title: "Third", optionsProvider: ThirdOption())
  var third: String?
  @Parameter(title: "Fourth", optionsProvider: FourthOption())
  var fourth: String?
  @Parameter(title: "Fifth", optionsProvider: FifthOption())
  var fifth: String?
  @Parameter(title: "Sixth", optionsProvider: SixthOption())
  var sixth: String?

  static var parameterSummary: some ParameterSummary {
    When(widgetFamily: .equalTo, .systemMedium) {
      Summary {
        \.$first
        \.$second
        \.$third
        \.$fourth
        \.$fifth
        \.$sixth
      }
    } otherwise: {
      When(widgetFamily: .equalTo, .accessoryRectangular) {
        Summary {
          \.$first
          \.$second
          \.$third
        }
      } otherwise: {
        Summary { \.$choice }
      }
    }
  }

  /// Nil when nothing is turned on.
  func one(from offered: [Tracked]) -> Tracked? {
    offered.first { $0.choiceLabel == choice } ?? .usualOne(of: offered)
  }

  /// What the first `count` places show. Leaves out any set to nothing, and any
  /// this family does not track: iOS can pick the defaults before sign-in, or
  /// while everything is turned off. If that leaves none, shows the usual ones.
  func several(_ count: Int, from offered: [Tracked]) -> [Tracked] {
    let usual = Tracked.usualSeveral(of: offered)
    let shown = [first, second, third, fourth, fifth, sixth].prefix(count).enumerated().compactMap {
      place, picked in
      guard let picked else { return usual.indices.contains(place) ? usual[place] : nil }
      return offered.first { $0.choiceLabel == picked }
    }
    return shown.isEmpty ? Array(usual.prefix(count)) : shown
  }
}

private let nothing = "Nothing"

private var offeredNow: [Tracked] { TimeSinceStore.snapshot?.offered ?? Tracked.allCases }

extension Tracked {
  var choiceLabel: String {
    switch self {
    case .sleep: "Time Awake or Asleep"
    case .sleepToday: "Sleep Time Today"
    case .diaper: "Last Diaper"
    case .pee: "Last Pee"
    case .poo: "Last Poo"
    case .bottle: "Last Bottle"
    case .breastMilk: "Last Breast Milk"
    case .formula: "Last Formula"
    case .solids: "Last Solids"
    case .pump: "Last Pump"
    case .vitaminD: "Vitamin D"
    }
  }

  fileprivate static func usualOne(of offered: [Tracked]) -> Tracked? {
    offered.contains(.bottle) ? .bottle : offered.first
  }

  /// The timers at the top of the app, or whatever else is turned on.
  fileprivate static func usualSeveral(of offered: [Tracked]) -> [Tracked] {
    let timers = offered.filter { [.sleep, .pee, .poo, .bottle, .solids, .pump].contains($0) }
    return timers.isEmpty ? offered : timers
  }
}

struct OneOption: DynamicOptionsProvider {
  func results() -> [String] { offeredNow.map(\.choiceLabel) }
  func defaultResult() -> String? { Tracked.usualOne(of: offeredNow)?.choiceLabel }
}

/// Each place starts with a different timer, which takes a type of its own.
private func placeOptions() -> [String] { offeredNow.map(\.choiceLabel) + [nothing] }

private func usualLabel(_ place: Int) -> String {
  let usual = Tracked.usualSeveral(of: offeredNow)
  return usual.indices.contains(place) ? usual[place].choiceLabel : nothing
}

struct FirstOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(0) }
}

struct SecondOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(1) }
}

struct ThirdOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(2) }
}

struct FourthOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(3) }
}

struct FifthOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(4) }
}

struct SixthOption: DynamicOptionsProvider {
  func results() -> [String] { placeOptions() }
  func defaultResult() -> String? { usualLabel(5) }
}
