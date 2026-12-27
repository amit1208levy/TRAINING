/// A budget to earn by meeting the week's goals, and what each workout is worth
/// so that together they add up to it.
public struct BudgetPlan: Codable, Equatable, Sendable {
    public enum Period: String, Codable, CaseIterable, Sendable {
        case week, month

        /// At most what a week with a single workout can pay for it.
        public var allowed: ClosedRange<Agorot> { self == .week ? 5000...PayRules.allowed.upperBound : 20_000...430_000 }
        public var step: Agorot { self == .week ? 1000 : 5000 }

        fileprivate func clamp(_ amount: Agorot) -> Agorot { min(allowed.upperBound, max(allowed.lowerBound, amount)) }
        fileprivate func round(_ amount: Agorot) -> Agorot { clamp((amount + step / 2) / step * step) }
    }

    /// How a run compares with a strength workout.
    private struct Ratio: Codable, Equatable, Sendable { let run: Agorot; let strength: Agorot }

    public static let allowedRunKilometers = 1...42
    private static let shekel: Agorot = 100

    /// Setting one sets the other to about the same, so looking at the budget the
    /// other way and going back changes nothing.
    private var weekAmount: Agorot = 0
    private var monthAmount: Agorot = 0
    public private(set) var period: Period
    public private(set) var goals: Goals
    public private(set) var isByDistance: Bool
    /// How long a usual run is. Turns the amount for a run into an amount for a kilometer.
    public private(set) var runKilometers: Int
    /// What a usual run is worth.
    public private(set) var run: Agorot = 0
    public private(set) var strength: Agorot = 0
    /// Nil until the user changes the app's suggestion, where every workout is worth the same.
    private var ratio: Ratio?

    public init(
        amount: Agorot = 30_000, period: Period = .week, goals: Goals = Goals(run: 2, strength: 1),
        isByDistance: Bool = true, runKilometers: Int = 5
    ) {
        self.period = period
        self.goals = goals
        self.isByDistance = isByDistance
        self.runKilometers = Self.clamp(runKilometers)
        setAmount(amount)
    }

    /// The budget that fits amounts chosen one by one, before there was a budget.
    public init(goals: Goals, pay: PayRules) {
        self.init(goals: goals)
        let run: Agorot
        switch pay.run {
        case .fixed(let amount): run = amount; isByDistance = false
        case .perKilometer(let amount): run = amount * runKilometers
        }
        // Without goals there is nothing to divide, and the amounts stay as they were.
        (self.run, strength) = (run, pay.strength)
        if run > 0, strength > 0, run != strength { ratio = Ratio(run: run, strength: strength) }
        setAmount(weeklyTotal)
    }

    /// The budget for the chosen period.
    public var amount: Agorot { period == .week ? weekAmount : monthAmount }

    /// What a kilometer is worth.
    public var kilometer: Agorot { run / runKilometers }

    public var pay: PayRules { PayRules(run: isByDistance ? .perKilometer(kilometer) : .fixed(run), strength: strength) }

    /// The part of the budget for one week. A year has 12 months and 52 weeks, so a month is 13/3 weeks.
    public var weeklyBudget: Agorot { period == .week ? amount : amount * 3 / 13 }

    /// What a week adds to the balance when its goals are met with usual runs.
    public var weeklyTotal: Agorot { goals.run * run + goals.strength * strength }

    public var isSuggestion: Bool { ratio == nil }

    /// One amount can change only when another one takes the difference, and is still worth something.
    public var canAdjust: Bool {
        goals.run > 0 && goals.strength > 0 && goals.run * runUnit + goals.strength * Self.shekel <= weeklyBudget
    }

    public var runRange: ClosedRange<Agorot> {
        Self.range(unit: runUnit, count: goals.run, budget: weeklyBudget - goals.strength * Self.shekel)
    }

    public var strengthRange: ClosedRange<Agorot> {
        Self.range(unit: Self.shekel, count: goals.strength, budget: weeklyBudget - goals.run * runUnit)
    }

    // MARK: Changes. The amounts follow, in the ratio the user chose.

    public mutating func setAmount(_ amount: Agorot) {
        switch period {
        case .week:
            weekAmount = Period.week.clamp(amount)
            monthAmount = Period.month.round(weekAmount * 13 / 3)
        case .month:
            monthAmount = Period.month.clamp(amount)
            weekAmount = Period.week.round(monthAmount * 3 / 13)
        }
        divide()
    }

    public mutating func setPeriod(_ period: Period) {
        self.period = period
        divide()
    }

    public mutating func setGoals(_ goals: Goals) {
        self.goals = goals
        divide()
    }

    public mutating func setByDistance(_ isByDistance: Bool) {
        self.isByDistance = isByDistance
        divide()
    }

    public mutating func setRunKilometers(_ kilometers: Int) {
        runKilometers = Self.clamp(kilometers)
        divide()
    }

    /// Strength workouts get what is left of the budget.
    public mutating func setRun(_ amount: Agorot) {
        guard canAdjust else { return }
        run = min(runRange.upperBound, max(runRange.lowerBound, amount / runUnit * runUnit))
        strength = (weeklyBudget - goals.run * run) / goals.strength / Self.shekel * Self.shekel
        keepRatio()
    }

    /// Runs get what is left of the budget.
    public mutating func setStrength(_ amount: Agorot) {
        guard canAdjust else { return }
        strength = min(strengthRange.upperBound, max(strengthRange.lowerBound, amount / Self.shekel * Self.shekel))
        run = (weeklyBudget - goals.strength * strength) / goals.run / runUnit * runUnit
        keepRatio()
    }

    public mutating func useSuggestion() {
        ratio = nil
        divide()
    }

    /// Amounts that were changed back to the suggestion are a suggestion again.
    private mutating func keepRatio() {
        var suggested = self
        suggested.useSuggestion()
        ratio = run == suggested.run && strength == suggested.strength ? nil : Ratio(run: run, strength: strength)
    }

    // MARK: Dividing

    /// A run is worth whole shekels, and a kilometer whole half shekels. With no strength
    /// workouts to take what is left, a kilometer is rounded less, to ten agorot.
    private var runUnit: Agorot {
        isByDistance ? runKilometers * (goals.strength > 0 ? Self.shekel / 2 : Self.shekel / 10) : Self.shekel
    }

    /// Never goes over the budget. A kind without a goal keeps its ratio to the other one.
    private mutating func divide() {
        guard goals.run + goals.strength > 0 else { return }
        let wanted = ratio ?? Ratio(run: 1, strength: 1)
        let exact = weeklyBudget * wanted.run / (goals.run * wanted.run + goals.strength * wanted.strength)
        let low = exact / runUnit * runUnit
        // Of the round amounts just below and above the exact one, the better leaves
        // little of the budget unused and stays close to the ratio.
        let options = [low, low + runUnit].filter { goals.run * $0 <= weeklyBudget }.map { run in
            let left = weeklyBudget - goals.run * run
            let exact = goals.strength > 0 ? left / goals.strength : run * wanted.strength / wanted.run
            let strength = exact / Self.shekel * Self.shekel
            let miss = left - goals.strength * strength + abs(run - strength * wanted.run / wanted.strength)
            return (run: run, strength: strength, miss: miss)
        }
        guard let best = options.min(by: { $0.miss < $1.miss }) else { return }
        run = best.run
        strength = best.strength
    }

    private static func range(unit: Agorot, count: Int, budget: Agorot) -> ClosedRange<Agorot> {
        unit...max(unit, budget / max(1, count) / unit * unit)
    }

    private static func clamp(_ kilometers: Int) -> Int {
        min(allowedRunKilometers.upperBound, max(allowedRunKilometers.lowerBound, kilometers))
    }
}
