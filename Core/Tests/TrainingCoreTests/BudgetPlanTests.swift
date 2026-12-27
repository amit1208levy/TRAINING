import XCTest
@testable import TrainingCore

final class BudgetPlanTests: XCTestCase {
    private func plan(
        _ amount: Agorot = 30_000, _ period: BudgetPlan.Period = .week, run: Int = 2, strength: Int = 1, byDistance: Bool = false, kilometers: Int = 5
    ) -> BudgetPlan {
        BudgetPlan(amount: amount, period: period, goals: Goals(run: run, strength: strength), isByDistance: byDistance, runKilometers: kilometers)
    }

    private func amounts(_ plan: BudgetPlan) -> [Agorot] { [plan.run, plan.strength] }

    private func suggestions(_ plan: BudgetPlan, for kind: WorkoutKind?) -> [[Agorot]] {
        var plan = plan
        plan.prefer(kind)
        return plan.suggestions.map(amounts)
    }

    // MARK: Dividing evenly

    func testEveryWorkoutIsWorthTheSame() {
        XCTAssertEqual(amounts(plan()), [10_000, 10_000])
        XCTAssertEqual(amounts(plan(strength: 2)), [7500, 7500])
        XCTAssertEqual(plan().pay, PayRules(run: .fixed(10_000), strength: 10_000))
        XCTAssertEqual(plan(byDistance: true).pay, PayRules(run: .perKilometer(2000), strength: 10_000))
        XCTAssertEqual(plan().suggestions.first, plan())
    }

    func testRoundAmounts() {
        XCTAssertEqual(amounts(plan(10_000)), [3300, 3400], "33 + 33 + 34 is exactly 100 ₪")
        XCTAssertEqual(amounts(plan(10_400, run: 4)), [2100, 2000])
        XCTAssertEqual(amounts(plan(10_000, run: 3, strength: 5)), [1300, 1200], "99 of 100 ₪ is closer than 96")
        XCTAssertEqual(amounts(plan(byDistance: true, kilometers: 7)), [9940, 10_100], "14.2 ₪ for a kilometer")
        XCTAssertEqual(plan(run: 3, byDistance: true, kilometers: 21).kilometer, 360)
        XCTAssertEqual(plan(5000, run: 5, byDistance: true, kilometers: 10).kilometer, 84, "ten agorot is 5 ₪ a week, too much of 50 ₪")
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
        for budget in stride(from: 5000, through: 100_000, by: 2500) {
            for run in 0...14 {
                for strength in 0...14 where run + strength > 0 {
                    for kilometers in [nil, 3, 10, 42] {
                        var even = plan(budget, run: run, strength: strength, byDistance: kilometers != nil, kilometers: kilometers ?? 5)
                        let about = "\(budget), \(run) runs, \(strength) strength, \(kilometers ?? 0) km"
                        if kilometers == nil, run + strength < 14 {
                            XCTAssertLessThan(budget - even.weeklyTotal, 1300, about)
                            XCTAssertLessThanOrEqual(abs(even.run - even.strength), 600, about)
                        }
                        for kind in [nil, WorkoutKind.run, .strength] {
                            even.prefer(kind)
                            for p in even.suggestions {
                                XCTAssertLessThanOrEqual(p.weeklyTotal, budget, about)
                                XCTAssertGreaterThan(min(p.run, p.strength), 0, about)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: What is worth more

    func testSuggestionsForWhatIsWorthMore() {
        XCTAssertEqual(suggestions(plan(byDistance: true), for: .run), [[10_750, 8500], [11_250, 7500], [12_000, 6000]])
        XCTAssertEqual(suggestions(plan(byDistance: true), for: .strength), [[9250, 11_500], [8500, 13_000], [7500, 15_000]])
        XCTAssertEqual(suggestions(plan(byDistance: true), for: nil), [[10_000, 10_000], [7500, 15_000]])
        XCTAssertEqual(suggestions(plan(strength: 2), for: .run), [[8300, 6700], [9000, 6000], [10_000, 5000]])
        XCTAssertEqual(suggestions(plan(120_000, .month), for: .strength), [[8500, 10_600], [7900, 11_800], [6900, 13_800]])
    }

    func testChoosingASuggestion() {
        var p = plan(strength: 2)
        p.prefer(.run)
        XCTAssertEqual(p, p.suggestions[1], "starts from the middle one")
        p = p.suggestions[2]
        XCTAssertEqual(p.split, .much)
        XCTAssertEqual(p.suggestions.map(p.isUsing), [false, false, true])
        p.setAmount(60_000)
        XCTAssertEqual(amounts(p), [20_000, 10_000], "still twice as much")
        p.prefer(.strength)
        XCTAssertEqual(amounts(p), [10_000, 20_000])
        p.prefer(nil)
        XCTAssertEqual(amounts(p), [15_000, 15_000])
    }

    func testTheSameSuggestionIsShownOnce() {
        var p = plan().suggestions[1]
        XCTAssertEqual(p.split, .halves)
        p.setGoals(Goals(run: 2, strength: 2))
        XCTAssertEqual(p.suggestions.map(\.split), [.even], "with as many runs, half for each kind is the same for each workout")
        XCTAssertTrue(p.isUsing(p.suggestions[0]))
        p.setGoals(Goals(run: 3, strength: 2))
        XCTAssertEqual(amounts(p), [5000, 7500], "still half for each kind")
    }

    func testNothingToPreferWithOnlyOneKind() {
        for p in [plan(strength: 0), plan(run: 0)] {
            for kind in [nil, WorkoutKind.run, .strength] {
                XCTAssertEqual(suggestions(p, for: kind), [amounts(p)])
            }
        }
    }

    func testThePreferredKindIsWorthMore() {
        for budget in stride(from: 10_000, through: 100_000, by: 5000) {
            for run in 1...5 {
                for strength in 1...5 {
                    for kilometers in [nil, 1, 5, 10, 21, 42] {
                        let even = plan(budget, run: run, strength: strength, byDistance: kilometers != nil, kilometers: kilometers ?? 5)
                        let about = "\(budget), \(run) runs, \(strength) strength, \(kilometers ?? 0) km"
                        for (kind, mine, other) in [(WorkoutKind.run, 0, 1), (.strength, 1, 0)] {
                            var last = 0
                            for amounts in suggestions(even, for: kind) {
                                XCTAssertGreaterThan(amounts[mine], amounts[other], about)
                                XCTAssertGreaterThanOrEqual(amounts[mine], last, about)
                                last = amounts[mine]
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: The user's own amounts

    func testOneAmountTakesFromTheOther() {
        var p = plan(strength: 2)
        p.setRun(8000)
        XCTAssertEqual(amounts(p), [8000, 7000])
        p.setStrength(9000)
        XCTAssertEqual(amounts(p), [6000, 9000])
        XCTAssertEqual(p.weeklyTotal, 30_000)
        XCTAssertTrue(p.hasOwnAmounts)
        XCTAssertEqual(p.suggestions, plan(strength: 2).suggestions, "the suggestions stay, to go back to")
        XCTAssertFalse(p.isUsing(p))
    }

    func testOwnAmountsStartFromTheChosenSuggestion() {
        var p = plan()
        p.prefer(.strength)
        let suggested = p
        p.useOwnAmounts()
        XCTAssertTrue(p.hasOwnAmounts)
        XCTAssertEqual(amounts(p), amounts(suggested))
        XCTAssertEqual(p.suggestions[1], suggested)
        p.prefer(.run)
        XCTAssertFalse(p.hasOwnAmounts, "choosing what is worth more asks for suggestions again")
    }

    func testStepsAreRoundAmounts() {
        var p = plan(byDistance: true)
        p.prefer(.run)
        XCTAssertEqual([p.kilometer, p.strength], [2250, 7500])
        p.stepRun(up: true)
        XCTAssertEqual([p.kilometer, p.strength], [2300, 7000])
        p.stepStrength(up: true)
        XCTAssertEqual([p.kilometer, p.strength], [2250, 7500])

        p = plan(10_000)
        p.stepRun(up: true)
        XCTAssertEqual(amounts(p), [3500, 3000], "from 33 ₪")
        p.stepRun(up: false)
        XCTAssertEqual(amounts(p), [3000, 4000])

        p = plan(10_000, byDistance: true, kilometers: 30)
        XCTAssertEqual(p.kilometer, 111)
        p.stepRun(up: true)
        XCTAssertEqual(p.kilometer, 120, "ten agorot at a time, because half a shekel for 60 km is 30 of the 100 ₪")
    }

    func testStepsStopAtTheEnds() {
        for kilometers in [nil, 1, 5, 42] {
            for budget in [5000, 30_000, 100_000] {
                var p = plan(budget, run: 14, strength: 14, byDistance: kilometers != nil, kilometers: kilometers ?? 5)
                for _ in 0..<500 { p.stepRun(up: true) }
                XCTAssertEqual(p.run, p.runRange.upperBound)
                XCTAssertGreaterThan(p.strength, 0)
                for _ in 0..<500 { p.stepRun(up: false) }
                XCTAssertEqual(p.run, p.runRange.lowerBound)
                for _ in 0..<500 { p.stepStrength(up: false) }
                XCTAssertEqual(p.strength, p.strengthRange.lowerBound)
                for _ in 0..<500 { p.stepStrength(up: true) }
                XCTAssertEqual(p.strength, p.strengthRange.upperBound)
                XCTAssertGreaterThan(p.run, 0)
            }
        }
    }

    func testOwnRatioIsKept() {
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
        p.setRun(100)
        p.setAmount(5000)
        XCTAssertEqual(amounts(p), [100, 4800], "also with a smaller budget")
        p.useOwnAmounts()
        p.setAmount(30_000)
        XCTAssertEqual(amounts(p), [100, 29_800], "asking for own amounts again changes nothing")
    }

    func testNoOwnAmountsWithOnlyOneKind() {
        for var p in [plan(strength: 0), plan(run: 0)] {
            let before = p
            p.setRun(p.runRange.upperBound)
            p.setStrength(p.strengthRange.upperBound)
            p.useOwnAmounts()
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

    func testBudgetStepsToRoundAmounts() {
        for (amount, period, less, more) in [(9500, .week, 9000, 10_000), (30_000, .week, 29_000, 31_000), (5000, .week, 5000, 6000),
                                             (122_000, .month, 120_000, 125_000)] as [(Agorot, BudgetPlan.Period, Agorot, Agorot)] {
            var up = plan(amount, period), down = up
            up.stepAmount(up: true)
            down.stepAmount(up: false)
            XCTAssertEqual([down.amount, up.amount], [less, more])
        }
    }

    // MARK: With the ledger

    func testAWeekThatMeetsTheGoalsEarnsTheBudget() throws {
        let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
        let sunday = weeks.calendar.date(from: DateComponents(year: 2026, month: 12, day: 20, hour: 9))!
        for p in [plan(), plan(byDistance: true), plan(10_000), plan(120_000, .month, run: 3, strength: 2, byDistance: true, kilometers: 8)] {
            var ledger = Ledger(weeks: weeks, plan: p)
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
        XCTAssertTrue(p.hasOwnAmounts)
        p = p.suggestions[0]
        XCTAssertEqual(amounts(p), [3000, 3000])

        let fixed = PayRules(run: .fixed(4000), strength: 4000)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 3, strength: 0), pay: fixed).pay, fixed)
        XCTAssertFalse(BudgetPlan(goals: Goals(run: 3, strength: 0), pay: before).hasOwnAmounts)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 0, strength: 0), pay: before).amount, 5000)
        XCTAssertEqual(BudgetPlan(goals: Goals(run: 0, strength: 0), pay: before).pay, before)
    }

    func testSavingAndOpening() throws {
        var p = plan(120_000, .month, byDistance: true)
        p.prefer(.strength)
        p.setStrength(12_000)
        XCTAssertEqual(try JSONDecoder().decode(BudgetPlan.self, from: JSONEncoder().encode(p)), p)
    }
}
