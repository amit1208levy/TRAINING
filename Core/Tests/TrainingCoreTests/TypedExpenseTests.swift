import XCTest
@testable import TrainingCore

/// Payments typed in by hand, such as a transfer in Bit. 20 December 2026 is a Sunday.
final class TypedExpenseTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)

    private func at(_ day: Int, _ hour: Int = 12) -> Date {
        weeks.calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func ledger() throws -> Ledger {
        var ledger = Ledger(weeks: weeks, goals: Goals(run: 2, strength: 1), pay: PayRules(run: .fixed(4000), strength: 4000))
        try ledger.add(Workout(kind: .run, startedAt: at(20, 7), distanceMeters: 5000), now: at(20, 9))
        return ledger
    }

    func testAmountMustBeValid() {
        XCTAssertNil(Expense(paidAt: at(21), title: "ביט", amount: 0, method: .bit))
        XCTAssertNil(Expense(paidAt: at(21), title: "ביט", amount: -500, method: .bit))
        XCTAssertNil(Expense(paidAt: at(21), title: "ביט", amount: Expense.maxAmount + 1, method: .bit))
        XCTAssertEqual(Expense(paidAt: at(21), title: "ביט", amount: Expense.maxAmount, method: .bit)?.amount, Expense.maxAmount)
    }

    func testTitleIsCleaned() throws {
        let expense = try XCTUnwrap(Expense(paidAt: at(21), title: "  פיצה\n עם\tחברים ", amount: 3000, method: .bit))
        XCTAssertEqual(expense.merchant, "פיצה עם חברים")
        let long = try XCTUnwrap(Expense(paidAt: at(21), title: String(repeating: "א", count: 200), amount: 3000, method: .cash))
        XCTAssertEqual(long.merchant.count, Expense.maxTextLength)
    }

    func testCountsLikeApplePay() throws {
        var l = try ledger()
        let bit = try XCTUnwrap(Expense(paidAt: at(21), title: "פיצה", amount: 2500, method: .bit))
        XCTAssertTrue(l.addTyped(bit, now: at(21, 13)))
        l.add(Expense(paidAt: at(22), merchant: "קפה", amount: 1000))

        let s = l.summary(now: at(22, 13))
        XCTAssertEqual([s.earned, s.spent, s.balance], [4000, 3500, 500])
        XCTAssertEqual(s.expenses.map(\.isManual), [false, true])
        XCTAssertEqual(s.expenses.last?.method, .bit)
    }

    func testCanNotBeDatedLater() throws {
        var l = try ledger()
        let later = try XCTUnwrap(Expense(paidAt: at(23), title: "", amount: 2500, method: .cash))
        XCTAssertFalse(l.addTyped(later, now: at(22)))
        XCTAssertTrue(l.expenses.isEmpty)
    }

    func testApplePayIsNotTypedIn() throws {
        var l = try ledger()
        XCTAssertFalse(l.addTyped(Expense(paidAt: at(21), merchant: "קפה", amount: 1000), now: at(22)))
        XCTAssertTrue(l.expenses.isEmpty)
    }

    func testAddedOnce() throws {
        var l = try ledger()
        let bit = try XCTUnwrap(Expense(paidAt: at(21), title: "פיצה", amount: 2500, method: .bit))
        XCTAssertTrue(l.addTyped(bit, now: at(22)))
        XCTAssertFalse(l.addTyped(bit, now: at(22)))
        XCTAssertEqual(l.expenses.count, 1)
    }

    func testReplace() throws {
        var l = try ledger()
        let bit = try XCTUnwrap(Expense(paidAt: at(21), title: "פיצה", amount: 2500, method: .bit))
        l.addTyped(bit, now: at(22))

        let fixed = try XCTUnwrap(Expense(id: bit.id, paidAt: at(20), title: "פיצה ושתייה", amount: 3200, method: .cash))
        XCTAssertTrue(l.replace(fixed, now: at(22)))
        XCTAssertEqual(l.expenses, [fixed])
        XCTAssertEqual(l.summary(now: at(22)).spent, 3200)

        let later = try XCTUnwrap(Expense(id: bit.id, paidAt: at(25), title: "פיצה", amount: 100, method: .cash))
        XCTAssertFalse(l.replace(later, now: at(22)))
        let unknown = try XCTUnwrap(Expense(paidAt: at(21), title: "", amount: 100, method: .cash))
        XCTAssertFalse(l.replace(unknown, now: at(22)))
        XCTAssertEqual(l.expenses, [fixed])
    }

    func testApplePayIsNotReplacedOrRemoved() throws {
        var l = try ledger()
        let applePay = Expense(paidAt: at(21), merchant: "קפה", amount: 1000)
        l.add(applePay)
        let typed = try XCTUnwrap(Expense(id: applePay.id, paidAt: at(21), title: "קפה", amount: 1, method: .cash))
        XCTAssertFalse(l.replace(typed, now: at(22)))
        XCTAssertFalse(l.remove(expense: applePay.id))
        XCTAssertEqual(l.expenses, [applePay])
    }

    func testRemove() throws {
        var l = try ledger()
        let bit = try XCTUnwrap(Expense(paidAt: at(21), title: "פיצה", amount: 2500, method: .bit))
        l.addTyped(bit, now: at(22))
        XCTAssertTrue(l.remove(expense: bit.id))
        XCTAssertFalse(l.remove(expense: bit.id))
        XCTAssertEqual(l.summary(now: at(22)).balance, 4000)
    }

    /// Files from before payments could be typed in have no method: they are Apple Pay.
    func testOldFilesReadAsApplePay() throws {
        let old = #"{"id":"6B1E7C3A-0E2C-4C7A-9C8D-3F1A2B4C5D6E","paidAt":0,"merchant":"קפה","amount":1290}"#
        let expense = try JSONDecoder().decode(Expense.self, from: Data(old.utf8))
        XCTAssertNil(expense.method)
        XCTAssertFalse(expense.isManual)

        let typed = try XCTUnwrap(Expense(paidAt: at(21), title: "ביט", amount: 2500, method: .bit))
        XCTAssertEqual(try JSONDecoder().decode(Expense.self, from: JSONEncoder().encode(typed)), typed)
    }
}
