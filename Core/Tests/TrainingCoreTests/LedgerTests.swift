import XCTest
@testable import TrainingCore

/// Weeks run Sunday to Saturday. 20 December 2026 is a Sunday.
final class LedgerTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
    private let byDistance = PayRules(run: .perKilometer(500), strength: 4000)
    private let fixed = PayRules(run: .fixed(4000), strength: 4000)

    private func at(_ day: Int, _ hour: Int = 12, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
        weeks.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func ledger(run: Int = 2, strength: Int = 1, pay: PayRules? = nil, policy: OverspendPolicy = .goNegative) -> Ledger {
        Ledger(weeks: weeks, goals: Goals(run: run, strength: strength), pay: pay ?? fixed, policy: policy)
    }

    private func run(_ date: Date, _ meters: Int? = 5000) -> Workout { Workout(kind: .run, startedAt: date, distanceMeters: meters) }
    private func gym(_ date: Date) -> Workout { Workout(kind: .strength, startedAt: date) }
    private func pay(_ amount: Agorot?, _ date: Date) -> Expense { Expense(paidAt: date, merchant: "קפה", amount: amount) }

    private func assertRejected(_ expected: WorkoutRejection, _ ledger: Ledger, _ workout: Workout, now: Date, line: UInt = #line) {
        var copy = ledger
        XCTAssertThrowsError(try copy.add(workout, now: now), line: line) { XCTAssertEqual($0 as? WorkoutRejection, expected, line: line) }
        XCTAssertEqual(copy, ledger, "a rejected workout must change nothing", line: line)
    }

    // MARK: The week shown in the approved sketch

    func testSketchWeek() throws {
        var l = ledger(pay: byDistance)
        try l.add(run(at(15), 13_000), now: at(15, 13)) // last week: 65 ₪
        XCTAssertEqual(try l.add(run(at(20, 7), 8000), now: at(20, 9)), 4000)
        XCTAssertEqual(try l.add(run(at(22, 7), 10_000), now: at(22, 9)), 5000)
        l.add(pay(1600, at(20))); l.add(pay(2400, at(22))); l.add(pay(4700, at(23)))

        var s = l.summary(now: at(24, 21))
        XCTAssertEqual([s.carriedOver, s.earned, s.spent, s.balance], [6500, 9000, 8700, 6800])
        XCTAssertEqual(s.done, [.run: 2, .strength: 0])
        XCTAssertFalse(s.bonusIsOn)

        XCTAssertEqual(try l.preview(gym(at(24, 20, 10)), now: at(24, 21)), WorkoutPreview(amount: 4000, completesGoals: true, hasBonus: false))
        try l.add(gym(at(24, 20, 10)), now: at(24, 21))
        s = l.summary(now: at(24, 21))
        XCTAssertEqual(s.balance, 10_800)
        XCTAssertTrue(s.bonusIsOn)
    }

    // MARK: Bonus

    func testBonusOnlyAfterBothGoals() throws {
        var l = ledger(run: 1, strength: 1)
        XCTAssertEqual(try l.add(run(at(20)), now: at(20, 13)), 4000)
        XCTAssertEqual(try l.add(run(at(21)), now: at(21, 13)), 4000, "strength goal is still open")
        XCTAssertEqual(try l.add(gym(at(22)), now: at(22, 13)), 4000, "the workout that completes the goals is not extra")
        XCTAssertEqual(try l.add(run(at(23)), now: at(23, 13)), 6000)
        XCTAssertEqual(try l.add(gym(at(24)), now: at(24, 13)), 6000)
    }

    func testPreview() throws {
        var l = ledger(run: 1, strength: 1)
        XCTAssertEqual(try l.preview(run(at(21)), now: at(24)), WorkoutPreview(amount: 4000, completesGoals: false, hasBonus: false))
        try l.add(run(at(21)), now: at(24))
        try l.add(gym(at(22)), now: at(24))
        let saved = l
        XCTAssertEqual(try l.preview(run(at(23)), now: at(24)), WorkoutPreview(amount: 6000, completesGoals: false, hasBonus: true))
        XCTAssertEqual(try l.preview(run(at(20)), now: at(24)), WorkoutPreview(amount: 4000, completesGoals: false, hasBonus: false),
                       "done before the goals were met, so it is not extra")
        XCTAssertThrowsError(try l.preview(run(at(21)), now: at(24))) { XCTAssertEqual($0 as? WorkoutRejection, .alreadyCounted) }
        XCTAssertEqual(l, saved, "a preview must change nothing")
    }

    func testBonusResetsEveryWeek() throws {
        var l = ledger(run: 1, strength: 0)
        try l.add(run(at(20)), now: at(20, 13))
        XCTAssertEqual(try l.add(run(at(21)), now: at(21, 13)), 6000)
        XCTAssertEqual(try l.add(run(at(27)), now: at(27, 13)), 4000)
    }

    func testKindWithoutGoalNeverGetsBonus() throws {
        var l = ledger(run: 1, strength: 0)
        try l.add(run(at(20)), now: at(20, 13))
        XCTAssertEqual(try l.add(gym(at(21)), now: at(21, 13)), 4000)
        var none = ledger(run: 0, strength: 0)
        XCTAssertEqual(try none.add(run(at(20)), now: at(20, 13)), 4000)
        XCTAssertFalse(none.summary(now: at(20, 14)).bonusIsOn)
    }

    func testUploadOrderDoesNotChangeTheWeek() throws {
        let week = [run(at(20), 4000), gym(at(21)), run(at(22), 10_000), run(at(23), 21_100)]
        for order in [[0, 1, 2, 3], [3, 2, 1, 0], [2, 0, 3, 1], [1, 3, 0, 2]] {
            var l = ledger(run: 1, strength: 1, pay: byDistance)
            var added = 0
            for (minute, index) in order.enumerated() { added += try l.add(week[index], now: at(24, 12, minute)) }
            // 20 + 40 + 50 × 1.5 + 105.5 × 1.5
            XCTAssertEqual(added, 2000 + 4000 + 7500 + 15_825, "\(order)")
            XCTAssertEqual(l.summary(now: at(24, 13)).balance, added)
        }
    }

    func testWorkoutsOfTheWeek() throws {
        var l = ledger(run: 1, strength: 1)
        try l.add(run(at(19)), now: at(19, 13))
        for (day, kind) in [(23, WorkoutKind.run), (20, .strength), (22, .run)] {
            try l.add(Workout(kind: kind, startedAt: at(day), distanceMeters: 5000), now: at(24))
        }
        let s = l.summary(now: at(24))
        XCTAssertEqual(s.workouts.map(\.workout.startedAt), [at(20), at(22), at(23)], "in the order they were done")
        XCTAssertEqual(s.workouts.map(\.amount), [4000, 4000, 6000])
        XCTAssertEqual(s.workouts.map(\.hasBonus), [false, false, true])
        XCTAssertEqual(s.earned, 14_000)
    }

    // MARK: Amounts

    func testDistancePayRoundsOnce() throws {
        var l = ledger(run: 1, strength: 0, pay: byDistance)
        XCTAssertEqual(try l.add(run(at(20), 10_010), now: at(20, 13)), 5005)
        XCTAssertEqual(try l.add(run(at(21), 5001), now: at(21, 13)), 3751, "5.001 km × 5 ₪ × 1.5 = 37.5075 ₪")
    }

    func testValuesAreClamped() {
        XCTAssertEqual(Goals(run: -3, strength: 99), Goals(run: 0, strength: 14))
        XCTAssertEqual(PayRules(run: .fixed(-1), strength: .max), PayRules(run: .fixed(0), strength: 100_000))
    }

    // MARK: Which workouts count

    func testSameWorkoutCountsOnce() throws {
        var l = ledger()
        try l.add(gym(at(24, 20, 10)), now: at(24, 21))
        assertRejected(.alreadyCounted, l, gym(at(24, 20, 10)), now: at(24, 21, 5))
        assertRejected(.alreadyCounted, l, run(at(24, 20, 10).addingTimeInterval(30)), now: at(24, 21, 5))
    }

    func testOnlyThisWeekCounts() throws {
        var l = ledger()
        assertRejected(.notThisWeek, l, run(at(19, 23, 59)), now: at(20, 0, 0))
        XCTAssertNoThrow(try l.add(run(at(20, 0, 0)), now: at(26, 23, 59)))
        assertRejected(.inTheFuture, l, run(at(24, 12, 1)), now: at(24, 12, 0))
    }

    func testDistanceIsChecked() throws {
        assertRejected(.missingDistance, ledger(pay: byDistance), run(at(20), nil), now: at(21))
        for bad in [0, -5, 300_001, .max] { assertRejected(.invalidDistance, ledger(), run(at(20), bad), now: at(21)) }
        var l = ledger()
        XCTAssertEqual(try l.add(run(at(20), nil), now: at(21)), 4000, "a fixed amount needs no distance")
    }

    // MARK: Goals

    func testGoalChangeStartsNextWeek() throws {
        func budget(run: Int, strength: Int) -> BudgetPlan { BudgetPlan(amount: 8000, goals: Goals(run: run, strength: strength), isByDistance: false) }
        var l = Ledger(weeks: weeks, plan: budget(run: 2, strength: 0))
        try l.add(run(at(20)), now: at(20, 13))
        l.setPlan(budget(run: 1, strength: 0), now: at(21))
        XCTAssertEqual(try l.add(run(at(22)), now: at(22, 13)), 4000, "lowering the goal midweek gives no bonus")
        XCTAssertEqual(l.plan.goals, Goals(run: 1, strength: 0))
        XCTAssertEqual(l.goals(at: at(26, 23, 59)).run, 2)
        XCTAssertEqual(l.goals(at: at(27, 0, 0)).run, 1)
        l.setPlan(budget(run: 5, strength: 1), now: at(23))
        XCTAssertEqual(l.goals(at: at(27)), Goals(run: 5, strength: 1), "the last change before the week starts wins")
        l.setPlan(budget(run: 2, strength: 0), now: at(24))
        XCTAssertEqual(l.goalChanges.count, 1, "changing back leaves nothing pending")
    }

    // MARK: Budget

    func testBudgetStartsNextWeek() throws {
        let hundredEach = BudgetPlan(amount: 30_000, goals: Goals(run: 2, strength: 1), isByDistance: false)
        let twoHundredEach = BudgetPlan(amount: 40_000, goals: Goals(run: 1, strength: 1), isByDistance: false)
        var l = Ledger(weeks: weeks, plan: hundredEach)
        XCTAssertEqual(try l.add(run(at(20)), now: at(20, 13)), 10_000, "the first budget starts right away")
        XCTAssertFalse(l.changesNextWeek(now: at(20, 14)))

        l.setPlan(BudgetPlan(amount: 90_000), now: at(21))
        l.setPlan(twoHundredEach, now: at(22))
        XCTAssertEqual(l.plan, twoHundredEach)
        XCTAssertTrue(l.changesNextWeek(now: at(22)))
        XCTAssertEqual(try l.add(gym(at(23)), now: at(23, 13)), 10_000)
        XCTAssertEqual(try l.add(run(at(26, 22)), now: at(26, 23, 59)), 10_000, "the whole week goes by the budget it started with")
        XCTAssertEqual(l.goals(at: at(26, 23, 59)), hundredEach.goals)

        XCTAssertEqual(try l.add(run(at(27, 7)), now: at(27, 8)), 20_000, "the last one chosen before the week started")
        XCTAssertEqual(l.goals(at: at(27)), twoHundredEach.goals)
        XCTAssertFalse(l.changesNextWeek(now: at(27)))

        l.setPlan(hundredEach, now: at(28))
        XCTAssertEqual(l.summary(now: at(28)).earned, 20_000, "workouts that were added keep their amounts")
        XCTAssertEqual(l.pay(at: at(28)), twoHundredEach.pay)
        XCTAssertEqual(l.pay(at: at(3, month: 1, year: 2027)), hundredEach.pay)
        l.setPlan(twoHundredEach, now: at(29))
        XCTAssertFalse(l.changesNextWeek(now: at(29)), "changing back leaves nothing waiting")
    }

    /// On a phone where amounts were chosen one by one, before there were budgets.
    func testFirstBudgetStartsRightAway() throws {
        var l = ledger(run: 1, strength: 1, pay: byDistance)
        XCTAssertEqual(l.plan, BudgetPlan(goals: Goals(run: 1, strength: 1), pay: byDistance))
        try l.add(run(at(20)), now: at(20, 13))
        XCTAssertTrue(l.planStartsNow)

        for amount in [40_000, 50_000, 30_000] { l.setPlan(BudgetPlan(amount: amount), now: at(21)) }
        XCTAssertTrue(l.planStartsNow, "it can be changed until a workout is counted by it")
        XCTAssertFalse(l.changesNextWeek(now: at(21)))
        XCTAssertEqual(l.goals(at: at(20, 0)), Goals(run: 2, strength: 1), "this week goes by the new goals")
        XCTAssertEqual(l.goals(at: at(19)), Goals(run: 1, strength: 1), "the weeks before it don't")
        XCTAssertEqual(l.summary(now: at(21)).earned, 2500, "a workout from before keeps its amount")

        XCTAssertEqual(try l.add(run(at(22)), now: at(22, 13)), 10_000, "20 ₪ for a kilometer")
        XCTAssertFalse(l.planStartsNow)
        l.setPlan(BudgetPlan(amount: 60_000), now: at(23))
        XCTAssertEqual(l.pay(at: at(23)), BudgetPlan().pay)
        XCTAssertTrue(l.changesNextWeek(now: at(23)))
        XCTAssertFalse(l.planStartsNow)
        XCTAssertFalse(try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(l)).planStartsNow)
        l.setPlan(BudgetPlan(), now: at(28))
        XCTAssertEqual(l.pay(at: at(28)), BudgetPlan(amount: 60_000).pay, "only the first budget starts midweek, also before a workout")
    }

    func testFirstBudgetOfANewPhoneCanBeCorrected() throws {
        var l = Ledger(weeks: weeks, plan: BudgetPlan(amount: 90_000))
        l.setPlan(BudgetPlan(), now: at(23))
        XCTAssertEqual(l.pay(at: at(23)), BudgetPlan().pay)
        XCTAssertEqual(try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(l)), l)
        try l.add(gym(at(24)), now: at(24, 13))
        XCTAssertFalse(l.planStartsNow)
    }

    // MARK: Expenses

    func testExpenseWithoutAmountWaits() {
        var l = ledger()
        let kiosk = pay(0, at(24))
        XCTAssertNil(kiosk.amount)
        l.add(kiosk)
        XCTAssertEqual(l.summary(now: at(25)).balance, 0)
        for bad in [-1, 10_000_001] { XCTAssertFalse(l.setAmount(bad, forExpense: kiosk.id)) }
        XCTAssertFalse(l.setAmount(500, forExpense: UUID()))
        XCTAssertTrue(l.setAmount(1250, forExpense: kiosk.id))
        XCTAssertEqual(l.summary(now: at(25)).balance, -1250)
        XCTAssertTrue(l.setAmount(0, forExpense: kiosk.id), "the payment did not go through")
        XCTAssertEqual(l.summary(now: at(25)).balance, 0)
        XCTAssertEqual(l.summary(now: at(25)).expenses.first?.amount, 0, "corrected, so it no longer waits")
    }

    func testTypedAmountIsMarked() {
        var l = ledger()
        let missing = pay(nil, at(24)), wrong = pay(500, at(24)), untouched = pay(700, at(24))
        for expense in [missing, wrong, untouched] { l.add(expense) }
        l.setAmount(-1, forExpense: wrong.id)
        l.setAmount(500, forExpense: wrong.id)
        XCTAssertEqual(l.expenses.map(\.typedAmount), [nil, nil, nil], "nothing changed yet")

        for amount in [900, 0, 1200] {
            l.setAmount(amount, forExpense: missing.id)
            l.setAmount(amount, forExpense: wrong.id)
            XCTAssertEqual(l.expenses.map(\.typedAmount), [.added, .corrected, nil])
        }
    }

    func testPaymentFromShortcuts() {
        let paid = Expense(paidAt: at(20), merchant: "  קפה הפינה ", amountText: "\u{200F}12.90 \u{200F}₪")
        XCTAssertEqual(paid.merchant, "קפה הפינה")
        XCTAssertEqual(paid.amount, 1290)
        XCTAssertNil(paid.unreadAmount)

        let abroad = Expense(paidAt: at(20), merchant: nil, amountText: "US$5.00\n")
        XCTAssertEqual(abroad.merchant, "")
        XCTAssertNil(abroad.amount)
        XCTAssertEqual(abroad.unreadAmount, "US$5.00")

        for (text, unread) in [(nil, nil), ("", nil), ("0.00 ₪", "0.00 ₪")] as [(String?, String?)] {
            let expense = Expense(paidAt: at(20), merchant: "קפה", amountText: text)
            XCTAssertNil(expense.amount)
            XCTAssertEqual(expense.unreadAmount, unread)
        }
    }

    func testExpensesOfTheWeek() {
        var l = ledger()
        let old = pay(nil, at(16)), first = pay(1600, at(20, 9)), second = pay(500, at(20, 18)), last = pay(4700, at(26, 23, 59))
        for expense in [first, old, pay(9900, at(17)), last, second] { l.add(expense) }

        var s = l.summary(now: at(26, 23, 59))
        XCTAssertEqual(s.expenses, [last, second, first, old], "newest first, with the older one that has no amount")
        XCTAssertEqual(s.spentByDay.map(\.spent), [2100, 0, 0, 0, 0, 0, 4700])
        XCTAssertEqual(s.spentByDay.map(\.day), (20...26).map { at($0, 0) })
        XCTAssertEqual(s.lastDay, at(26, 0))
        XCTAssertEqual(s.spent, 6800)

        l.setAmount(300, forExpense: old.id)
        s = l.summary(now: at(26, 23, 59))
        XCTAssertEqual(s.expenses, [last, second, first])
        XCTAssertEqual([s.carriedOver, s.spent], [-10_200, 6800], "it belongs to the week it was paid in")
    }

    func testMerchantIsCleaned() {
        XCTAssertEqual(Expense(paidAt: at(20), merchant: "  קפה\n\u{0} הפינה ", amount: 1).merchant, "קפה הפינה")
        XCTAssertEqual(Expense(paidAt: at(20), merchant: String(repeating: "a", count: 500), amount: 1).merchant.count, 80)
        XCTAssertNil(pay(-100, at(20)).amount)
        XCTAssertNil(pay(10_000_001, at(20)).amount)
    }

    // MARK: Overspending. Earn 40, spend 100, then earn 40 more, then a new week.

    private func overspent(_ policy: OverspendPolicy) throws -> Ledger {
        var l = ledger(run: 5, policy: policy)
        try l.add(run(at(20)), now: at(20, 13))
        l.add(pay(10_000, at(21)))
        return l
    }

    func testGoNegative() throws {
        var l = try overspent(.goNegative)
        XCTAssertEqual(l.summary(now: at(22)).balance, -6000)
        try l.add(run(at(22)), now: at(22, 13))
        XCTAssertEqual(l.summary(now: at(23)).balance, -2000)
        XCTAssertEqual(l.summary(now: at(27)).carriedOver, -2000)
    }

    func testClearAtWeekEnd() throws {
        var l = try overspent(.clearAtWeekEnd)
        XCTAssertEqual(l.summary(now: at(26, 23, 59)).balance, -6000)
        XCTAssertEqual(l.summary(now: at(27, 0, 0)).balance, 0)
        try l.add(run(at(27)), now: at(27, 13))
        let s = l.summary(now: at(28))
        XCTAssertEqual([s.carriedOver, s.balance], [0, 4000])
    }

    func testStopAtZero() throws {
        var l = try overspent(.stopAtZero)
        XCTAssertEqual(l.summary(now: at(22)).balance, 0)
        try l.add(run(at(22)), now: at(22, 13))
        XCTAssertEqual(l.summary(now: at(23)).balance, 4000)
    }

    func testPolicyChangeKeepsExistingDebt() throws {
        var l = try overspent(.goNegative)
        l.setPolicy(.stopAtZero, now: at(22))
        XCTAssertEqual(l.summary(now: at(22)).balance, -6000, "switching is not a way out of a debt")
        l.add(pay(1000, at(23)))
        XCTAssertEqual(l.summary(now: at(23, 13)).balance, -6000)
    }

    // MARK: Weeks

    func testUnspentMoneyMovesOn() throws {
        for policy in OverspendPolicy.allCases {
            var l = ledger(policy: policy)
            try l.add(run(at(20)), now: at(20, 13))
            let s = l.summary(now: at(10, month: 1, year: 2027))
            XCTAssertEqual([s.carriedOver, s.earned, s.balance], [4000, 0, 4000], "\(policy)")
        }
    }

    func testWeeksAcrossClockChanges() {
        for (month, day) in [(3, 22), (10, 25)] { // Israel moves its clocks inside these weeks
            let start = at(day, 0, month: month)
            for offset in 0..<7 { XCTAssertEqual(weeks.weekStart(of: at(day + offset, 23, 59, month: month)), start) }
            XCTAssertEqual(weeks.nextWeekStart(after: start), at(day + 7, 0, month: month))
            XCTAssertEqual(ledger().summary(now: at(day + 6, month: month)).spentByDay.map(\.day), (0..<7).map { at(day + $0, 0, month: month) })
        }
    }

    func testMondayWeeks() {
        let monday = WeekCalendar(firstWeekday: 2, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
        XCTAssertEqual(monday.weekStart(of: at(27)), at(21, 0))
    }

    func testSavingAndLoading() throws {
        var l = try overspent(.clearAtWeekEnd)
        l.setGoals(Goals(run: 3, strength: 3), from: at(27, 0))
        l.add(pay(nil, at(23)))
        let copy = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(copy, l)
        XCTAssertEqual(copy.summary(now: at(28)), l.summary(now: at(28)))
    }

    func testEmpty() {
        let s = ledger().summary(now: at(24))
        XCTAssertEqual([s.carriedOver, s.earned, s.spent, s.balance], [0, 0, 0, 0])
        XCTAssertEqual(s.weekStart, at(20, 0))
    }
}
