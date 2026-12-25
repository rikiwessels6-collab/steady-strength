import XCTest
@testable import SteadyCore

final class SafetyCopyTests: XCTestCase {
    private var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Brisbane")!
        return c
    }
    private func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }

    func testNamesRoundTrip() {
        let when = date("2026-12-24T21:15:02Z")   // 7:15:02 am on the 25th in Brisbane
        let name = SafetyCopyPlan.fileName(.beforeRestore, at: when, calendar: cal)
        XCTAssertEqual(name, "safety-before-restore-20261225-071502.json")
        let parsed = SafetyCopyPlan.parse(name, calendar: cal)
        XCTAssertEqual(parsed?.reason, .beforeRestore)
        XCTAssertEqual(parsed?.date, when)
        XCTAssertEqual(SafetyCopyPlan.parse(SafetyCopyPlan.fileName(.daily, at: when, calendar: cal), calendar: cal)?.reason, .daily)
        XCTAssertNil(SafetyCopyPlan.parse("safety-daily-2026.json", calendar: cal))
        XCTAssertNil(SafetyCopyPlan.parse("SteadyStrength-backup-2026-12-25.json", calendar: cal))
        XCTAssertNil(SafetyCopyPlan.parse("safety-weekly-20261225-071502.json", calendar: cal))
    }

    func testKeepsTheNewestThreeOfEachKind() {
        let daily = (1...5).map { String(format: "safety-daily-202612%02d-080000.json", $0) }
        let restore = (1...2).map { String(format: "safety-before-restore-202612%02d-090000.json", $0) }
        let removed = SafetyCopyPlan.toRemove((daily + restore + ["notes.txt"]).shuffled())
        XCTAssertEqual(Set(removed), ["safety-daily-20261201-080000.json", "safety-daily-20261202-080000.json"])
    }

    func testDailyCopyOncePerDay() {
        let morning = date("2026-12-24T21:00:00Z")   // 7 am on the 25th
        XCTAssertTrue(SafetyCopyPlan.dailyIsDue(last: nil, now: morning, calendar: cal))
        XCTAssertFalse(SafetyCopyPlan.dailyIsDue(last: morning, now: date("2026-12-25T12:00:00Z"), calendar: cal))   // 10 pm, same day
        XCTAssertTrue(SafetyCopyPlan.dailyIsDue(last: morning, now: date("2026-12-25T14:30:00Z"), calendar: cal))    // 0:30 am on the 26th
    }
}
