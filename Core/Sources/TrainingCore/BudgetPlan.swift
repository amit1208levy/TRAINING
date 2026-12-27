/// A budget to earn by meeting the week's goals, and what each workout is worth
/// so that together they add up to it.
public struct BudgetPlan: Codable, Equatable, Sendable {
    public enum Period: String, Codable, CaseIterable, Sendable {
        case week, month

        /// At most what a week with a single workout can pay for it.
        public var allowed: ClosedRange<Agorot> { self == .week ? 5000...PayRules.allowed.upperBound : 20_000...430_000 }
        var step: Agorot { self == .week ? 1000 : 5000 }

        fileprivate func clamp(_ amount: Agorot) -> Agorot { min(allowed.upperBound, max(allowed.lowerBound, amount)) }
        fileprivate func round(_ amount: Agorot) -> Agorot { clamp((amount + step / 2) / step * step) }
    }

    /// The ways to divide the budget that the app suggests.
    public enum Split: String, Codable, Sendable {
        /// Both kinds are worth the same: every workout pays the same amount, or each kind gets half of the budget.
        case even, halves
        /// The preferred kind pays a little more than the other, one and a half times as much, or twice as much.
        case little, more, much
    }

    /// How a run compares with a strength workout.
    private struct Ratio: Codable, Equatable, Sendable { let run: Int; let strength: Int }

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
    /// The kind that is worth more to the user. Nil when both are worth the same.
    public private(set) var preferred: WorkoutKind?
    public private(set) var split = Split.even
    /// Set when the user chooses other amounts than the app suggests.
    private var ownRatio: Ratio?
    /// What a usual run is worth.
    public private(set) var run: Agorot = 0
    public private(set) var strength: Agorot = 0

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
        if isShared, run > 0, strength > 0, run != strength { ownRatio = Ratio(run: run, strength: strength) }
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

    /// Whether both kinds take part in the budget, so one can be worth more than the other.
    public var isShared: Bool { goals.run > 0 && goals.strength > 0 }

    /// What the app suggests, by what is worth more to the user. Choosing one means using it as
    /// the plan. With a small budget two can come out the same, and then only the first is here.
    public var suggestions: [BudgetPlan] {
        splits.reduce(into: []) { list, split in
            var plan = self
            plan.split = split
            plan.ownRatio = nil
            plan.divide()
            if !list.contains(where: { $0.paysLike(plan) }) { list.append(plan) }
        }
    }

    public var hasOwnAmounts: Bool { ownRatio != nil }

    public func isUsing(_ suggestion: BudgetPlan) -> Bool { !hasOwnAmounts && paysLike(suggestion) }

    public var runRange: ClosedRange<Agorot> {
        Self.range(unit: runUnit, count: goals.run, budget: weeklyBudget - goals.strength * Self.shekel)
    }

    public var strengthRange: ClosedRange<Agorot> {
        Self.range(unit: Self.shekel, count: goals.strength, budget: weeklyBudget - goals.run * runUnit)
    }

    // MARK: Changes. The amounts follow, and keep the ratio the user chose.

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

    /// To the next round amount: 10 ₪ for a week, 50 ₪ for a month.
    public mutating func stepAmount(up: Bool) { setAmount(Self.next(amount, step: period.step, up: up)) }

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

    /// Asks for the suggestions that fit what is worth more to the user, and starts from one of them.
    public mutating func prefer(_ kind: WorkoutKind?) {
        preferred = kind
        ownRatio = nil
        if !splits.contains(split) { split = kind == nil ? .even : .more }
        divide()
    }

    /// Starts from the amounts as they are. From here one amount can change, and the other takes the difference.
    public mutating func useOwnAmounts() {
        guard isShared, !hasOwnAmounts else { return }
        ownRatio = Ratio(run: run, strength: strength)
    }

    /// Strength workouts get what is left of the budget.
    public mutating func setRun(_ amount: Agorot) {
        guard isShared else { return }
        run = min(runRange.upperBound, max(runRange.lowerBound, amount / runUnit * runUnit))
        strength = (weeklyBudget - goals.run * run) / goals.strength / Self.shekel * Self.shekel
        ownRatio = Ratio(run: run, strength: strength)
    }

    /// Runs get what is left of the budget.
    public mutating func setStrength(_ amount: Agorot) {
        guard isShared else { return }
        strength = min(strengthRange.upperBound, max(strengthRange.lowerBound, amount / Self.shekel * Self.shekel))
        run = (weeklyBudget - goals.strength * strength) / goals.run / runUnit * runUnit
        ownRatio = Ratio(run: run, strength: strength)
    }

    /// To the next round amount: 5 ₪, or for a kilometer half a shekel, or ten agorot when the budget is small.
    public mutating func stepRun(up: Bool) {
        let step = isByDistance ? runKilometers * (budgetPerKilometer >= 5 * Self.shekel ? 50 : 10) : 5 * Self.shekel
        setRun(Self.next(run, step: step, up: up))
    }

    public mutating func stepStrength(up: Bool) { setStrength(Self.next(strength, step: 5 * Self.shekel, up: up)) }

    // MARK: Dividing

    private var splits: [Split] { preferred == nil ? [.even, .halves] : [.little, .more, .much] }

    private var ratio: Ratio {
        // A kind without a goal is worth the same as the other one.
        guard isShared else { return Ratio(run: 1, strength: 1) }
        if let ownRatio { return ownRatio }
        let percent: Int
        switch split {
        case .even: return Ratio(run: 1, strength: 1)
        case .halves: return Ratio(run: goals.strength, strength: goals.run)
        case .little: percent = 125
        case .more: percent = 150
        case .much: percent = 200
        }
        return preferred == .run ? Ratio(run: percent, strength: 100) : Ratio(run: 100, strength: percent)
    }

    /// The week's budget for each kilometer of the week's runs.
    private var budgetPerKilometer: Agorot { weeklyBudget / (max(1, goals.run) * runKilometers) }

    /// The amount for a run is a multiple of this. A kilometer is worth half shekels, or less round
    /// amounts when half a shekel for each kilometer of the week is too much of the budget.
    private var runUnit: Agorot {
        guard isByDistance else { return Self.shekel }
        switch budgetPerKilometer {
        case (25 * Self.shekel)...: return runKilometers * 50
        case (2 * Self.shekel)...: return runKilometers * 10
        default: return runKilometers
        }
    }

    /// Never goes over the budget, and every workout is worth something.
    private mutating func divide() {
        guard goals.run + goals.strength > 0 else { return }
        let ratio = ratio
        let exact = weeklyBudget * ratio.run / (goals.run * ratio.run + goals.strength * ratio.strength)
        let low = exact / runUnit * runUnit
        // Of the round amounts just below and above the exact one, the better leaves
        // little of the budget unused and stays close to the ratio.
        let options = [low, low + runUnit]
            .map { isShared ? min(runRange.upperBound, max(runRange.lowerBound, $0)) : $0 }
            .filter { goals.run * $0 <= weeklyBudget }
            .map { run in
                let left = weeklyBudget - goals.run * run
                let strength = (goals.strength > 0 ? left / goals.strength : run) / Self.shekel * Self.shekel
                let miss = left - goals.strength * strength + abs(run - strength * ratio.run / ratio.strength)
                return (run: run, strength: strength, miss: miss)
            }
        guard let best = options.min(by: { $0.miss < $1.miss }) else { return }
        run = best.run
        strength = best.strength
    }

    private func paysLike(_ other: BudgetPlan) -> Bool { run == other.run && strength == other.strength }

    private static func next(_ amount: Agorot, step: Agorot, up: Bool) -> Agorot {
        up ? (amount / step + 1) * step : (amount - 1) / step * step
    }

    private static func range(unit: Agorot, count: Int, budget: Agorot) -> ClosedRange<Agorot> {
        unit...max(unit, budget / max(1, count) / unit * unit)
    }

    private static func clamp(_ kilometers: Int) -> Int {
        min(allowedRunKilometers.upperBound, max(allowedRunKilometers.lowerBound, kilometers))
    }
}
