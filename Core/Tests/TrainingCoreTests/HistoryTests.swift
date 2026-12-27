import XCTest
@testable import TrainingCore

/// Weeks run Sunday to Saturday. 20 December 2026 is a Sunday.
final class HistoryTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
    private let fixed = PayRules(run: .fixed(4000), strength: 4000)

    private func at(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        weeks.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func midnight(_ day: Int, month: Int = 12) -> Date { weeks.calendar.startOfDay(for: at(day, month: month)) }

    private func ledger(run: Int = 1, strength: Int = 1) -> Ledger {
        Ledger(weeks: weeks, goals: Goals(run: run, strength: strength), pay: fixed)
    }

    private func run(_ date: Date) -> Workout { Workout(kind: .run, startedAt: date, distanceMeters: 5000) }
    private func gym(_ date: Date) -> Workout { Workout(kind: .strength, startedAt: date) }

    /// Uploads the screenshot an hour after the workout started.
    private func add(_ workout: Workout, to ledger: inout Ledger) throws {
        try ledger.add(workout, now: workout.startedAt.addingTimeInterval(3600))
    }

    // MARK: Days

    func testDaysCoverTheLastFourWeeks() {
        let days = ledger().history(now: at(24, 21)).days
        XCTAssertEqual(days.count, 28)
        XCTAssertEqual(days.first?.day, midnight(29, month: 11))
        XCTAssertEqual(days.last?.day, midnight(26), "the days still to come this week are there too")
        XCTAssertEqual(Set(days.map(\.day)).count, 28)
        XCTAssertTrue(days.allSatisfy { $0.workouts == 0 && $0.earned == 0 })
        XCTAssertEqual(ledger().history(weeks: 1, now: at(24)).days.map(\.day), (20...26).map { midnight($0) })
    }

    func testEachDayShowsWhatItsWorkoutsEarned() throws {
        var l = ledger(run: 1, strength: 1)
        try add(run(at(8, 7)), to: &l)
        try add(run(at(21, 7)), to: &l)
        try add(gym(at(22, 18)), to: &l) // completes both goals
        try add(run(at(23, 7)), to: &l) // beyond the goals, one and a half times
        try add(gym(at(23, 19)), to: &l)
        let days = l.history(now: at(24, 21)).days
        func day(_ number: Int) -> [Int]? { days.first { $0.day == midnight(number) }.map { [$0.workouts, $0.earned] } }
        XCTAssertEqual(day(8), [1, 4000])
        XCTAssertEqual(day(21), [1, 4000])
        XCTAssertEqual(day(22), [1, 4000])
        XCTAssertEqual(day(23), [2, 12_000])
        XCTAssertEqual(day(24), [0, 0])
        XCTAssertEqual(days.reduce(0) { $0 + $1.earned }, 24_000)
    }

    func testOnlyWhatWasUploadedByNow() throws {
        var l = ledger()
        try l.add(run(at(21, 7)), now: at(23, 9))
        XCTAssertEqual(l.history(now: at(22)).days.reduce(0) { $0 + $1.workouts }, 0)
        XCTAssertEqual(l.history(now: at(23, 10)).days.reduce(0) { $0 + $1.workouts }, 1)
    }

    func testDaysStayMidnightsAcrossClockChanges() {
        // Israel moves its clocks back on 25 October 2026.
        let days = ledger().history(now: at(5, month: 11)).days
        XCTAssertEqual(days.first?.day, midnight(11, month: 10))
        XCTAssertEqual(days.last?.day, midnight(7, month: 11))
        for (day, next) in zip(days, days.dropFirst()) {
            let time = weeks.calendar.dateComponents([.hour, .minute], from: day.day)
            XCTAssertEqual([time.hour, time.minute], [0, 0])
            XCTAssertEqual(weeks.calendar.dateComponents([.day], from: day.day, to: next.day).day, 1)
        }
    }

    // MARK: Streak

    func testStreakCountsWeeksWithBothGoalsMet() throws {
        var l = ledger(run: 1, strength: 1)
        XCTAssertEqual(l.history(now: at(24)).streak, 0)
        try add(run(at(30, 7, month: 11)), to: &l) // 29 November – 5 December: no strength workout
        for sunday in [6, 13, 20] {
            try add(run(at(sunday + 1, 7)), to: &l)
            try add(gym(at(sunday + 2, 7)), to: &l)
        }
        XCTAssertEqual(l.history(now: at(26, 21)).streak, 3)

        try add(run(at(28, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(29, 21)).streak, 3, "until its goals are met, this week does not count or break the streak")
        try add(gym(at(29, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(29, 21)).streak, 4)
    }

    func testMissedWeekEndsTheStreak() throws {
        var l = ledger(run: 1, strength: 1)
        for sunday in [6, 20] {
            try add(run(at(sunday + 1, 7)), to: &l)
            try add(gym(at(sunday + 2, 7)), to: &l)
        }
        try add(run(at(14, 7)), to: &l) // 13–19 December: no strength workout
        XCTAssertEqual(l.history(now: at(24)).streak, 1)
        XCTAssertEqual(l.history(now: at(30)).streak, 1)
        XCTAssertEqual(l.history(now: at(5, month: 1, year: 2027)).streak, 0, "a week without workouts ends it")
    }

    func testStreakUsesTheGoalsOfEachWeek() throws {
        var l = ledger(run: 2, strength: 0)
        try add(run(at(7, 7)), to: &l)
        try add(run(at(8, 7)), to: &l)
        l.setGoals(Goals(run: 3, strength: 0), now: at(9)) // from 13 December
        try add(run(at(14, 7)), to: &l)
        try add(run(at(15, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(21)).streak, 0, "two runs no longer met the goal")
        try add(run(at(16, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(21)).streak, 2)
    }

    func testWeekWithoutGoalsEndsTheStreak() throws {
        var l = ledger(run: 1, strength: 0)
        try add(run(at(7, 7)), to: &l)
        l.setGoals(Goals(run: 0, strength: 0), now: at(9)) // from 13 December
        try add(run(at(14, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(10)).streak, 1)
        XCTAssertEqual(l.history(now: at(21)).streak, 0, "with no goals there is nothing to meet, as with the bonus")
    }

    // MARK: This month

    func testEarnedThisMonth() throws {
        var l = ledger(run: 1, strength: 1)
        try add(run(at(24, 7, month: 11)), to: &l)
        try add(run(at(30, 7, month: 11)), to: &l) // the same week as 1 and 2 December
        try add(gym(at(1, 7)), to: &l) // completes both goals
        try add(run(at(2, 7)), to: &l) // beyond the goals, one and a half times
        try add(run(at(22, 7)), to: &l)
        XCTAssertEqual(l.history(now: at(24)).earnedThisMonth, 4000 + 6000 + 4000)
        XCTAssertEqual(l.history(now: at(30, 21, month: 11)).earnedThisMonth, 8000, "only what was uploaded by then")
        XCTAssertEqual(l.history(now: at(1, month: 1, year: 2027)).earnedThisMonth, 0, "a new month starts from zero")
    }
}
