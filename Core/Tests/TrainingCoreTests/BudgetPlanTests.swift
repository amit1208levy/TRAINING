import XCTest
@testable import TrainingCore

final class BudgetPlanTests: XCTestCase {
    private func plan(
        _ amount: Agorot = 30_000, _ period: BudgetPlan.Period = .week, run: Int = 2, strength: Int = 1, byDistance: Bool = false, kilometers: Int = 5
    ) -> BudgetPlan {
        BudgetPlan(amount: amount, period: period, goals: Goals(run: run, strength: strength), isByDistance: byDistance, runKilometers: kilometers)
    }

    private func amounts(_ plan: BudgetPlan) -> [Agorot] { [plan.run, plan.strength] }

    // MARK: The suggestion

    func testEveryWorkoutIsWorthTheSame() {
        XCTAssertEqual(amounts(plan()), [10_000, 10_000])
        XCTAssertEqual(amounts(plan(strength: 2)), [7500, 7500])
        XCTAssertEqual(plan().pay, PayRules(run: .fixed(10_000), strength: 10_000))
        XCTAssertEqual(plan(byDistance: true).pay, PayRules(run: .perKilometer(2000), strength: 10_000))
        XCTAssertTrue(plan().isSuggestion)
    }

    func testRoundAmounts() {
        XCTAssertEqual(amounts(plan(10_000)), [3300, 3400], "33 + 33 + 34 is exactly 100 ₪")
        XCTAssertEqual(amounts(plan(10_400, run: 4)), [2100, 2000])
        XCTAssertEqual(amounts(plan(10_000, run: 3, strength: 5)), [1300, 1200], "99 of 100 ₪ is closer than 96")
        XCTAssertEqual(amounts(plan(byDistance: true, kilometers: 7)), [10_150, 9700], "14.5 ₪ for a kilometer; with 14 it is 98 and 104")
        XCTAssertEqual(plan(run: 3, byDistance: true, kilometers: 21).kilometer, 350, "73.5 and 79 ₪, not 84 and 48")
        XCTAssertEqual(plan(29_000, run: 5, strength: 0, byDistance: true, kilometers: 10).kilometer, 580)
    }

    func testOnlyOneKind() {
        XCTAssertEqual(plan(20_000, run: 3, strength: 0).run, 6600)
        XCTAssertEqual(plan(20_000, run: 0, strength: 3).strength, 6600)
        XCTAssertEqual(amounts(plan(strength: 0)), [15_000, 15_000], "a kind without a goal is worth the same as the other")
        XCTAssertEqual(amounts(plan(run: 0)), [30_000, 30_000])
    }

    func testNoGoalsKeepTheLastAmounts() {
        var p = plan()
        p.setGoals(Goals(run: 0, strength: 0))
        XCTAssertEqual(amounts(p), [10_000, 10_000])
        XCTAssertEqual(p.weeklyTotal, 0)
    }

    func testNeverOverTheBudget() {
        for budget in stride(from: 5000, through: 100_000, by: 1000) {
            for run in 0...7 {
                for strength in 0...7 where run + strength > 0 {
                    for kilometers in [nil, 3, 5, 10, 21] {
                        let p = plan(budget, run: run, strength: strength, byDistance: kilometers != nil, kilometers: kilometers ?? 5)
                        let about = "\(budget), \(run) runs, \(strength) strength, \(kilometers ?? 0) km"
                        XCTAssertLessThanOrEqual(p.weeklyTotal, budget, about)
                        guard kilometers == nil else { continue }
                        XCTAssertLessThan(budget - p.weeklyTotal, 700, about)
                        XCTAssertLessThanOrEqual(abs(p.run - p.strength), 400, about)
                        XCTAssertGreaterThan(min(p.run, p.strength), 0, about)
                    }
                }
            }
        }
    }

    // MARK: Changing the suggestion

    func testOneAmountTakesFromTheOther() {
        var p = plan(strength: 2)
        p.setRun(8000)
        XCTAssertEqual(amounts(p), [8000, 7000])
        XCTAssertFalse(p.isSuggestion)
        p.setStrength(9000)
        XCTAssertEqual(amounts(p), [6000, 9000])
        XCTAssertEqual(p.weeklyTotal, 30_000)
        p.useSuggestion()
        XCTAssertEqual(p, plan(strength: 2))
    }

    func testChangingBackToTheSuggestion() {
        var p = plan(10_000)
        p.setRun(p.run + 500)
        XCTAssertEqual(amounts(p), [3800, 2400])
        p.setRun(p.run - 500)
        XCTAssertEqual(p, plan(10_000), "33 and 34 ₪, as the app suggested")
    }

    func testChosenRatioIsKept() {
        var p = plan(strength: 2)
        p.setRun(10_000)
        XCTAssertEqual(amounts(p), [10_000, 5000])
        p.setAmount(60_000)
        XCTAssertEqual(amounts(p), [20_000, 10_000])
        p.setGoals(Goals(run: 1, strength: 1))
        XCTAssertEqual(amounts(p), [40_000, 20_000])
        p.setByDistance(true)
        XCTAssertEqual(p.kilometer, 8000)
        p.setRunKilometers(10)
        XCTAssertEqual(p.pay, PayRules(run: .perKilometer(4000), strength: 20_000))
    }

    func testAdjustingStopsBeforeTheOtherIsWorthNothing() {
        var p = plan()
        XCTAssertEqual(p.runRange, 100...14_900)
        XCTAssertEqual(p.strengthRange, 100...29_800)
        p.setRun(1_000_000)
        XCTAssertEqual(amounts(p), [14_900, 200])
        p.setRun(0)
        XCTAssertEqual(amounts(p), [100, 29_800])
        p.setStrength(0)
        XCTAssertEqual(amounts(p), [14_900, 100])
        XCTAssertEqual(plan(byDistance: true).runRange, 250...14_750, "between half a shekel and 29.5 ₪ for a kilometer")
    }

    func testNothingToAdjust() {
        for var p in [plan(strength: 0), plan(run: 0), plan(5000, run: 14, byDistance: true, kilometers: 42)] {
            let before = p
            XCTAssertFalse(p.canAdjust)
            p.setRun(p.runRange.upperBound)
            p.setStrength(p.strengthRange.upperBound)
            XCTAssertEqual(p, before)
        }
    }

    // MARK: Weekly and monthly

    func testMonthlyBudget() {
        var p = plan()
        p.setPeriod(.month)
        XCTAssertEqual(p.amount, 130_000)
        XCTAssertEqual(amounts(p), [10_000, 10_000])
        p.setPeriod(.week)
        XCTAssertEqual(p, plan())

        p = plan(120_000, .month)
        XCTAssertEqual(p.weeklyBudget, 27_692)
        XCTAssertEqual(amounts(p), [9200, 9200])
        p.setPeriod(.week)
        XCTAssertEqual(p.amount, 28_000)
    }

    func testLookingAtTheOtherPeriodChangesNothing() {
        for period in BudgetPlan.Period.allCases {
            for amount in stride(from: period.allowed.lowerBound, through: period.allowed.upperBound, by: period.step) {
                var p = plan(amount, period)
                p.setPeriod(period == .week ? .month : .week)
                XCTAssertTrue(p.period.allowed.contains(p.amount))
                XCTAssertEqual(p.amount % p.period.step, 0)
                p.setPeriod(period)
                XCTAssertEqual(p, plan(amount, period))
            }
        }
    }

    func testAYearOfWeeksFitsAYearOfMonths() {
        for amount in stride(from: 20_000, through: 430_000, by: 5000) {
            XCTAssertLessThanOrEqual(plan(amount, .month).weeklyTotal * 52, amount * 12)
        }
    }

    func testAmountsStayInRange() {
        XCTAssertEqual(plan(1).amount, 5000)
        XCTAssertEqual(plan(9_000_000, .month).amount, 430_000)
        XCTAssertEqual(plan(kilometers: 0).runKilometers, 1)
        for period in BudgetPlan.Period.allCases {
            let p = plan(period.allowed.upperBound, period, run: 1, strength: 0)
            XCTAssertEqual(p.pay.run, .fixed(p.run), "the ledger pays all of it")
        }
    }

    // MARK: With the ledger

    func testAWeekThatMeetsTheGoalsEarnsTheBudget() throws {
        let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
        let sunday = weeks.calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        for p in [plan(), plan(byDistance: true), plan(10_000), plan(120_000, .month, run: 3, strength: 2, byDistance: true, kilometers: 8)] {
            var ledger = Ledger(weeks: weeks, goals: p.goals, pay: p.pay)
            for i in 0..<p.goals.run {
                let start = sunday.addingTimeInterval(Double(i) * 3600)
                try ledger.add(Workout(kind: .run, startedAt: start, distanceMeters: p.runKilometers * 1000), now: start)
            }
            for i in 0..<p.goals.strength {
                let start = sunday.addingTimeInterval(Double(i) * 3600 + 86_400)
                try ledger.add(Workout(kind: .strength, startedAt: start), now: start)
            }
            let week = ledger.summary(now: sunday.addingTimeInterval(2 * 86_400))
            XCTAssertEqual(week.earned, p.weeklyTotal)
            XCTAssertTrue(week.bonusIsOn, "only a workout beyond the goals pays more than the budget")
        }
    }

    func testFromAmountsChosenBeforeThereWasABudget() {
        let before = PayRules(run: .perKilometer(500), strength: 4000)
        var p = BudgetPlan(goals: Goals(run: 2, strength: 1), pay: before)
        XCTAssertEqual(p.amount, 9000)
        XCTAssertEqual(p.pay, before)
        p.useSuggestion()
        XCTAssertEqual(amounts(p), [3000, 3000])

        let fixed = PayRules(run: .fixed(4000), strength: 4000)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 3, strength: 0), pay: fixed).pay, fixed)
        XCTAssertTrue(BudgetPlan(goals: Goals(run: 3, strength: 0), pay: fixed).isSuggestion)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 0, strength: 0), pay: before).amount, 5000)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 0, strength: 0), pay: before).pay, before)
    }

    func testSavingAndOpening() throws {
        var p = plan(120_000, .month, byDistance: true)
        p.setStrength(12_000)
        XCTAssertEqual(try JSONDecoder().decode(BudgetPlan.self, from: JSONEncoder().encode(p)), p)
    }
}
