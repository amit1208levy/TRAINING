import XCTest
@testable import TrainingCore

/// Weeks run Sunday to Saturday. 20 December 2026 is a Sunday.
final class ChartsTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)

    private func at(_ day: Int, _ hour: Int = 12, month: Int = 12) -> Date {
        weeks.calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func run(_ date: Date) -> Workout { Workout(kind: .run, startedAt: date, distanceMeters: 5000) }
    private func gym(_ date: Date) -> Workout { Workout(kind: .strength, startedAt: date) }
    private func pay(_ amount: Agorot, _ date: Date) -> Expense { Expense(paidAt: date, merchant: "קפה", amount: amount) }

    /// Two weeks back with both goals, last week with one run, and this week so far.
    private func ledger() throws -> Ledger {
        var l = Ledger(weeks: weeks, goals: Goals(run: 1, strength: 1), pay: PayRules(run: .fixed(4000), strength: 2000))
        try l.add(run(at(6)), now: at(6, 13)); try l.add(gym(at(7)), now: at(7, 13)); try l.add(run(at(8)), now: at(8, 13))
        l.add(pay(3000, at(9)))
        try l.add(run(at(13)), now: at(13, 13))
        l.add(pay(1500, at(15)))
        try l.add(gym(at(20)), now: at(20, 13))
        l.add(pay(500, at(21))); l.add(pay(9900, at(23))) // the second is still to come
        return l
    }

    func testWeeks() throws {
        let points = try ledger().weekPoints(count: 4, now: at(21, 18))
        XCTAssertEqual(points.map(\.weekStart), [at(29, 0, month: 11), at(6, 0), at(13, 0), at(20, 0)])
        XCTAssertEqual(points.map(\.earned), [0, 4000 + 2000 + 6000, 4000, 2000])
        XCTAssertEqual(points.map(\.spent), [0, 3000, 1500, 500])
        XCTAssertEqual(points.map(\.balance), [0, 9000, 11_500, 13_000])
        XCTAssertEqual(points.map(\.goalsAreMet), [false, true, false, false])
        XCTAssertEqual(points.map(\.isThisWeek), [false, false, false, true])
        XCTAssertEqual(points[1].done, [.run: 2, .strength: 1])
        XCTAssertEqual(points[3].done, [.run: 0, .strength: 1])
    }

    /// A past week is shown as it stood at its end, with all its payments.
    func testPastWeekEndsAtItsLastMoment() throws {
        var l = try ledger()
        l.add(pay(700, at(19, 23)))
        XCTAssertEqual(l.weekPoints(count: 2, now: at(21, 18))[0].spent, 1500 + 700)
    }

    func testMonths() throws {
        let points = try ledger().monthPoints(count: 3, now: at(21, 18))
        XCTAssertEqual(points.map(\.monthStart), [at(1, 0, month: 10), at(1, 0, month: 11), at(1, 0)])
        XCTAssertEqual(points.map(\.workouts), [0, 0, 5])
        XCTAssertEqual(points.map(\.earned), [0, 0, 4000 + 2000 + 6000 + 4000 + 2000])
        XCTAssertEqual(points.map(\.spent), [0, 0, 3000 + 1500 + 500])
    }

    /// The bonus a workout got in its week counts in its month too.
    func testMonthsAgreeWithTheWeekScreen() throws {
        let l = try ledger()
        XCTAssertEqual(l.monthPoints(count: 1, now: at(21, 18)).last?.earned, l.history(now: at(21, 18)).earnedThisMonth)
    }

    func testAtLeastOne() throws {
        let l = try ledger()
        XCTAssertEqual(l.weekPoints(count: 0, now: at(21)).count, 1)
        XCTAssertEqual(l.monthPoints(count: 0, now: at(21)).count, 1)
    }
}
