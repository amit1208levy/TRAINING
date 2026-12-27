import XCTest
@testable import TrainingCore

/// Weeks run Sunday to Saturday. 20 December 2026 is a Sunday, and 24 December a Thursday.
final class AlertsTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)

    private func at(_ day: Int, _ hour: Int = 12, _ minute: Int = 0) -> Date {
        weeks.calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func ledger(run: Int = 2, strength: Int = 1, policy: OverspendPolicy = .goNegative) -> Ledger {
        Ledger(weeks: weeks, goals: Goals(run: run, strength: strength), pay: PayRules(run: .fixed(4000), strength: 4000), policy: policy)
    }

    private func run(_ date: Date) -> Workout { Workout(kind: .run, startedAt: date, distanceMeters: 5000) }
    private func pay(_ amount: Agorot?, _ date: Date) -> Expense { Expense(paidAt: date, merchant: "קפה", amount: amount) }

    // MARK: Overspending

    func testOverspendWhenAPaymentTakesMoreThanIsLeft() throws {
        var l = ledger()
        try l.add(run(at(20, 7)), now: at(20, 9)) // 40 ₪ left
        XCTAssertFalse(l.overspends(after: { $0.add(self.pay(4000, self.at(21))) }, now: at(21)))
        XCTAssertTrue(l.overspends(after: { $0.add(self.pay(4001, self.at(21))) }, now: at(21)))
    }

    /// Below zero, the first payment that went past it was the one to tell about.
    func testNoAlertOnceBelowZero() {
        var l = ledger()
        l.add(pay(1000, at(20)))
        XCTAssertFalse(l.overspends(after: { $0.add(self.pay(500, self.at(21))) }, now: at(21)))
    }

    /// When the balance stops at zero, nothing is left for any payment.
    func testEveryPaymentAtZero() {
        var l = ledger(policy: .stopAtZero)
        l.add(pay(1000, at(20)))
        XCTAssertEqual(l.summary(now: at(21)).balance, 0)
        XCTAssertTrue(l.overspends(after: { $0.add(self.pay(500, self.at(21))) }, now: at(21)))
    }

    func testTypedAmountsAndTypedPayments() throws {
        var l = ledger()
        try l.add(run(at(20, 7)), now: at(20, 9))
        let waiting = pay(nil, at(20, 10))
        l.add(waiting)
        XCTAssertTrue(l.overspends(after: { $0.setAmount(5000, forExpense: waiting.id) }, now: at(21)))
        XCTAssertFalse(l.overspends(after: { $0.setAmount(0, forExpense: waiting.id) }, now: at(21)))

        let bit = try XCTUnwrap(Expense(paidAt: at(21), title: "פיצה", amount: 4500, method: .bit))
        XCTAssertTrue(l.overspends(after: { $0.addTyped(bit, now: self.at(21)) }, now: at(21)))
    }

    func testNoAlertForANewWorkoutOrAPaymentThatWasCut() throws {
        var l = ledger()
        let big = pay(3000, at(20, 10))
        try l.add(run(at(20, 7)), now: at(20, 9))
        l.add(big)
        XCTAssertFalse(l.overspends(after: { _ = try? $0.add(self.run(self.at(21, 7)), now: self.at(21, 9)) }, now: at(21, 9)))
        XCTAssertFalse(l.overspends(after: { $0.setAmount(100, forExpense: big.id) }, now: at(21)))
    }

    // MARK: Evening alerts

    func testThisWeekAndNext() {
        // Three workouts missing: out of reach on Friday evening, when only Friday and Saturday are left.
        let alerts = ledger().scheduledAlerts(now: at(20, 9))
        XCTAssertEqual(alerts.map(\.kind), [.reminder, .goalsOutOfReach, .reminder, .goalsOutOfReach])
        XCTAssertEqual(alerts.map(\.date), [at(24, 19), at(25, 19), at(31, 19), weeks.calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 19))!])
        XCTAssertEqual(alerts.map(\.missing), [3, 3, 3, 3])
        XCTAssertEqual(alerts[0].weekStart, at(20, 0))
    }

    func testMovesWithEveryWorkout() throws {
        var l = ledger()
        try l.add(run(at(20, 7)), now: at(20, 9))
        // Two missing: out of reach only on Saturday evening.
        XCTAssertEqual(l.scheduledAlerts(now: at(20, 9)).filter { $0.weekStart == at(20, 0) }.map(\.date), [at(24, 19), at(26, 19)])
        try l.add(run(at(21, 7)), now: at(21, 9))
        // One missing can always be done on the last day.
        XCTAssertEqual(l.scheduledAlerts(now: at(21, 9)).filter { $0.weekStart == at(20, 0) }.map(\.kind), [.reminder])
        try l.add(Workout(kind: .strength, startedAt: at(22, 7)), now: at(22, 9))
        XCTAssertTrue(l.scheduledAlerts(now: at(22, 9)).filter { $0.weekStart == at(20, 0) }.isEmpty)
    }

    func testOnlyWhatIsStillToCome() {
        let alerts = ledger().scheduledAlerts(now: at(24, 19, 30))
        XCTAssertEqual(alerts.filter { $0.weekStart == at(20, 0) }.map(\.kind), [.goalsOutOfReach])
    }

    func testTooManyMissingFromTheStart() {
        let alerts = ledger(run: 6, strength: 3).scheduledAlerts(now: at(20, 9))
        XCTAssertEqual(alerts.first { $0.kind == .goalsOutOfReach }?.date, at(20, 19))
    }

    func testNoGoalsNoAlerts() {
        XCTAssertTrue(ledger(run: 0, strength: 0).scheduledAlerts(now: at(20, 9)).isEmpty)
    }

    func testTurnedOff() {
        var settings = AlertSettings()
        settings[.reminder] = false
        XCTAssertEqual(Set(ledger().scheduledAlerts(now: at(20, 9), settings: settings).map(\.kind)), [.goalsOutOfReach])
        settings[.goalsOutOfReach] = false
        XCTAssertTrue(ledger().scheduledAlerts(now: at(20, 9), settings: settings).isEmpty)
        settings[.reminder] = true
        XCTAssertTrue(settings[.reminder])
        XCTAssertTrue(settings[.overspend])
    }

    func testSettingsAreSaved() throws {
        var settings = AlertSettings()
        settings[.overspend] = false
        XCTAssertEqual(try JSONDecoder().decode(AlertSettings.self, from: JSONEncoder().encode(settings)), settings)
    }

    func testSameWeekAndKindKeepTheirId() throws {
        var l = ledger()
        let before = l.scheduledAlerts(now: at(20, 9))
        try l.add(run(at(20, 7)), now: at(20, 9))
        let after = l.scheduledAlerts(now: at(20, 9))
        XCTAssertEqual(before.first { $0.kind == .goalsOutOfReach }?.id, after.first { $0.kind == .goalsOutOfReach }?.id)
    }
}
