import XCTest

@testable import Runner

/// The widgets repeat the app's sleep math in Swift, so it is checked here too.
final class TimeSinceTests: XCTestCase {
  private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
    let parts = DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute)
    return snapshot().calendar.date(from: parts)!
  }

  private func snapshot(
    sleeps: [Sleep] = [], vitaminDDays: [String] = [], timeZone: String = "America/New_York"
  ) -> TimeSinceSnapshot {
    TimeSinceSnapshot(
      familyPath: "", timeZone: timeZone, familyTimeZone: "America/New_York", dayStartHour: 7,
      usesEmulator: false, savedAt: Date(timeIntervalSince1970: 0), offered: Tracked.allCases,
      times: [:], sleeps: sleeps, vitaminDDays: vitaminDDays)
  }

  func testNothingRecorded() {
    XCTAssertEqual(snapshot().reading(.sleep, at: at(2, 9)), .missing)
    XCTAssertEqual(snapshot().reading(.poo, at: at(2, 9)), .missing)
    XCTAssertEqual(snapshot().reading(.sleepToday, at: at(2, 9)), .total(0))
  }

  func testASleepBothParentsLoggedCountsOnce() {
    let naps = snapshot(sleeps: [
      Sleep(start: at(2, 13, 10), end: at(2, 14)), Sleep(start: at(2, 13), end: at(2, 14, 30)),
    ])
    XCTAssertEqual(naps.reading(.sleep, at: at(2, 15)), .since(at(2, 14, 30)))
    XCTAssertEqual(naps.reading(.sleepToday, at: at(2, 15)), .total(90 * 60))
  }

  func testSleepTimeStartsWithTheDay() {
    let night = snapshot(sleeps: [Sleep(start: at(1, 20), end: nil)])
    XCTAssertEqual(night.reading(.sleep, at: at(2, 6)), .since(at(1, 20)))
    XCTAssertEqual(night.reading(.sleepToday, at: at(2, 6)), .total(0))
    XCTAssertEqual(night.reading(.sleepToday, at: at(2, 7)), .since(at(2, 7)))
    XCTAssertEqual(night.reading(.sleepToday, at: at(2, 8)), .since(at(2, 7)))
  }

  func testASleepLeftOpenDoesNotHoldUpNewerOnes() {
    let sleeps = snapshot(sleeps: [
      Sleep(start: at(5, 9), end: at(5, 10)), Sleep(start: at(1, 9), end: nil),
    ])
    XCTAssertEqual(sleeps.reading(.sleep, at: at(5, 12)), .since(at(5, 10)))
    XCTAssertEqual(sleeps.reading(.sleepToday, at: at(5, 12)), .total(3600))
  }

  func testVitaminDStartsOverAtTheFamilysMidnight() {
    let given = snapshot(vitaminDDays: ["2026-06-02"], timeZone: "Asia/Tokyo")
    XCTAssertEqual(given.reading(.vitaminD, at: at(2, 23, 59)), .done(true))
    XCTAssertEqual(given.reading(.vitaminD, at: at(3, 0)), .done(false))
    XCTAssertTrue(given.changes(after: at(2, 20)).contains(at(3, 0)))
  }

  func testWidgetsUpdateWhenANewDayStarts() {
    XCTAssertEqual(snapshot().changes(after: at(2, 20)), [at(3, 0), at(3, 7)])
  }

  func testTimesSavedByAnOlderAppStillShow() throws {
    let old = #"""
      {"familyPath":"","timeZone":"America/New_York","dayStartHour":7,"usesEmulator":false,
       "savedAt":0,"offered":["pee"],"times":{"pee":1000},"sleeps":[],"vitaminDDays":[]}
      """#
    let snapshot = try TimeSinceSnapshot(json: Data(old.utf8))
    XCTAssertEqual(snapshot.reading(.pee, at: at(2, 9)), .since(Date(timeIntervalSince1970: 1)))
  }
}
