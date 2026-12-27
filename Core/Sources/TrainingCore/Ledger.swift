import Foundation

public enum WorkoutRejection: Error, Equatable, Sendable {
    case alreadyCounted
    case notThisWeek
    case inTheFuture
    case missingDistance
    case invalidDistance
}

/// A workout with what it added to the balance.
public struct CountedWorkout: Equatable, Identifiable, Sendable {
    public let workout: Workout
    public let amount: Agorot
    /// The amount is one and a half times the usual one.
    public let hasBonus: Bool
    /// No two workouts start at the same time.
    public var id: Date { workout.startedAt }
}

public struct DayTotal: Equatable, Identifiable, Sendable {
    /// Midnight at the start of the day.
    public let day: Date
    public let spent: Agorot
    public var id: Date { day }
}

public struct WeekSummary: Equatable, Sendable {
    public let weekStart: Date
    public let lastDay: Date
    public let goals: Goals
    public let done: [WorkoutKind: Int]
    /// In the order they were done.
    public let workouts: [CountedWorkout]
    /// The week's payments, and older ones that still wait for an amount. Newest first.
    public let expenses: [Expense]
    /// Seven days, starting with the first day of the week.
    public let spentByDay: [DayTotal]
    /// The balance the week started with.
    public let carriedOver: Agorot
    public let earned: Agorot
    public let spent: Agorot
    /// Money left to spend now. Can be below zero.
    public let balance: Agorot
    /// True once both goals are met: further workouts pay one and a half times.
    public let bonusIsOn: Bool
}

/// What adding a workout would do, for showing it before confirming.
public struct WorkoutPreview: Equatable, Sendable {
    /// How much it would add to the balance.
    public let amount: Agorot
    public let completesGoals: Bool
    /// The amount is one and a half times the usual one.
    public let hasBonus: Bool
}

/// Everything the app remembers, and the rules that turn it into a balance.
/// Only facts are stored; amounts are always worked out from them.
public struct Ledger: Codable, Equatable, Sendable {
    public struct Entry: Codable, Equatable, Sendable {
        public let workout: Workout
        public let uploadedAt: Date
        /// The amounts in force at upload, so later changes don't touch the past.
        public let pay: PayRules
    }

    struct GoalChange: Codable, Equatable, Sendable { let from: Date; let goals: Goals }
    struct PolicyChange: Codable, Equatable, Sendable { let from: Date; let policy: OverspendPolicy }
    /// `isFirst` marks the first budget ever chosen, which did not wait for a new week.
    struct PlanChange: Codable, Equatable, Sendable { let from: Date; let plan: BudgetPlan; var isFirst: Bool? }

    public static let maxDistanceMeters = 300_000

    public let weeks: WeekCalendar
    /// What workouts are worth until the chosen budget starts.
    private(set) var pay: PayRules
    public private(set) var entries: [Entry] = []
    public private(set) var expenses: [Expense] = []
    private(set) var goalChanges: [GoalChange]
    private(set) var policyChanges: [PolicyChange]
    /// The budget as last chosen. Files from before there were budgets don't have it.
    private(set) var planChange: PlanChange?

    public init(weeks: WeekCalendar = WeekCalendar(), goals: Goals, pay: PayRules, policy: OverspendPolicy = .goNegative) {
        self.weeks = weeks
        self.pay = pay
        goalChanges = [GoalChange(from: .distantPast, goals: goals)]
        policyChanges = [PolicyChange(from: .distantPast, policy: policy)]
    }

    public init(weeks: WeekCalendar = WeekCalendar(), plan: BudgetPlan, policy: OverspendPolicy = .goNegative) {
        self.init(weeks: weeks, goals: plan.goals, pay: plan.pay, policy: policy)
        planChange = PlanChange(from: .distantPast, plan: plan, isFirst: true)
    }

    // MARK: Settings

    public func goals(at date: Date) -> Goals {
        let week = weeks.weekStart(of: date)
        return goalChanges.last { $0.from <= week }?.goals ?? goalChanges[0].goals
    }

    /// What workouts uploaded at `date` are worth.
    public func pay(at date: Date) -> PayRules {
        guard let planChange, planChange.from <= date else { return pay }
        return planChange.plan.pay
    }

    /// The budget as last chosen. It may be waiting for next week to start. Before a budget
    /// was chosen, it is the one that fits the goals and the amounts.
    public var plan: BudgetPlan {
        planChange?.plan ?? BudgetPlan(goals: goalChanges[goalChanges.count - 1].goals, pay: pay)
    }

    /// Whether a budget chosen now starts right away. That is so for the first one, until a
    /// workout is counted by it.
    public var planStartsNow: Bool {
        guard let planChange else { return true }
        return planChange.isFirst == true && !entries.contains { $0.uploadedAt >= planChange.from }
    }

    /// The first budget starts right away. Any other takes effect next week, goals and amounts
    /// together, so a goal can't be lowered midweek to reach the bonus.
    public mutating func setPlan(_ plan: BudgetPlan, now: Date) {
        if planStartsNow {
            planChange = PlanChange(from: planChange?.from ?? now, plan: plan, isFirst: true)
            setGoals(plan.goals, from: weeks.weekStart(of: now))
        } else {
            let next = weeks.nextWeekStart(after: now)
            pay = pay(at: now)
            planChange = PlanChange(from: next, plan: plan)
            setGoals(plan.goals, from: next)
        }
    }

    /// Whether a budget waits to start, and next week will have other goals or amounts than this one.
    public func changesNextWeek(now: Date) -> Bool {
        let next = weeks.nextWeekStart(after: now)
        return goals(at: next) != goals(at: now) || pay(at: next) != pay(at: now)
    }

    mutating func setGoals(_ goals: Goals, from week: Date) {
        goalChanges.removeAll { $0.from >= week }
        if goalChanges.last?.goals != goals { goalChanges.append(GoalChange(from: week, goals: goals)) }
    }

    public func policy(at date: Date) -> OverspendPolicy {
        policyChanges.last { $0.from <= date }?.policy ?? policyChanges[0].policy
    }

    public mutating func setPolicy(_ policy: OverspendPolicy, now: Date) {
        policyChanges.removeAll { $0.from >= now }
        if policyChanges.last?.policy != policy { policyChanges.append(PolicyChange(from: now, policy: policy)) }
    }

    // MARK: Workouts

    /// Checks a workout without saving it. Returns nil when it can be added.
    public func rejection(for workout: Workout, now: Date) -> WorkoutRejection? {
        if workout.startedAt > now { return .inTheFuture }
        // No one starts two workouts in the same minute, and screenshots show no seconds.
        let calendar = weeks.calendar
        if entries.contains(where: { calendar.isDate($0.workout.startedAt, equalTo: workout.startedAt, toGranularity: .minute) }) {
            return .alreadyCounted
        }
        if weeks.weekStart(of: workout.startedAt) != weeks.weekStart(of: now) { return .notThisWeek }
        if workout.kind == .run {
            if let distance = workout.distanceMeters {
                if !(1...Self.maxDistanceMeters).contains(distance) { return .invalidDistance }
            } else if case .perKilometer = pay(at: now).run {
                return .missingDistance
            }
        }
        return nil
    }

    /// Adds a workout and returns how much it added to the balance.
    @discardableResult
    public mutating func add(_ workout: Workout, now: Date) throws -> Agorot {
        if let rejection = rejection(for: workout, now: now) { throw rejection }
        let before = earned(inWeekOf: now)
        entries.append(Entry(workout: workout, uploadedAt: now, pay: pay(at: now)))
        return earned(inWeekOf: now) - before
    }

    public func preview(_ workout: Workout, now: Date) throws -> WorkoutPreview {
        var copy = self
        let amount = try copy.add(workout, now: now)
        let usual = Self.amount(Entry(workout: workout, uploadedAt: now, pay: pay(at: now)), bonus: false)
        return WorkoutPreview(
            amount: amount,
            completesGoals: copy.summary(now: now).bonusIsOn && !summary(now: now).bonusIsOn,
            hasBonus: amount > usual
        )
    }

    // MARK: Expenses

    public mutating func add(_ expense: Expense) { expenses.append(expense) }

    /// Adds a payment typed in by hand. Returns false if it is dated after `now`,
    /// or is an Apple Pay payment, which is recorded with `add`.
    @discardableResult
    public mutating func addTyped(_ expense: Expense, now: Date) -> Bool {
        guard expense.isManual, expense.paidAt <= now, !expenses.contains(where: { $0.id == expense.id }) else { return false }
        expenses.append(expense)
        return true
    }

    /// Replaces a payment typed in by hand. Apple Pay payments only take a typed amount,
    /// with `setAmount`. Returns false if there is no such payment typed in by hand, or
    /// the new one is dated after `now`.
    @discardableResult
    public mutating func replace(_ expense: Expense, now: Date) -> Bool {
        guard expense.isManual, expense.paidAt <= now,
              let index = expenses.firstIndex(where: { $0.id == expense.id && $0.isManual }) else { return false }
        expenses[index] = expense
        return true
    }

    /// Takes out a payment typed in by hand. Apple Pay payments stay, so the list
    /// shows every one of them; one that did not go through gets the amount zero.
    @discardableResult
    public mutating func remove(expense id: UUID) -> Bool {
        guard let index = expenses.firstIndex(where: { $0.id == id && $0.isManual }) else { return false }
        expenses.remove(at: index)
        return true
    }

    /// Fills in or corrects an amount. Zero is for a payment that did not go
    /// through. Returns false if the amount is not valid.
    @discardableResult
    public mutating func setAmount(_ amount: Agorot, forExpense id: UUID) -> Bool {
        guard (0...Expense.maxAmount).contains(amount), let index = expenses.firstIndex(where: { $0.id == id }) else { return false }
        if expenses[index].typedAmount == nil, expenses[index].amount != amount {
            expenses[index].typedAmount = expenses[index].amount == nil ? .added : .corrected
        }
        expenses[index].amount = amount
        return true
    }

    // MARK: Results

    public func summary(now: Date) -> WeekSummary {
        let week = weeks.weekStart(of: now), next = weeks.nextWeekStart(after: now)
        let days = weeks.days(ofWeekStarting: week)
        let goals = goals(at: now)
        let workouts = Self.counted(entries.filter { $0.uploadedAt <= now && weeks.weekStart(of: $0.workout.startedAt) == week }, goals: goals)
        let done = Dictionary(uniqueKeysWithValues: WorkoutKind.allCases.map { kind in
            (kind, workouts.filter { $0.workout.kind == kind }.count)
        })
        let paid = expenses.filter { $0.paidAt >= week && $0.paidAt < next && $0.paidAt <= now }
        let waiting = expenses.filter { $0.paidAt < week && $0.amount == nil }
        let result = balance(at: now)
        return WeekSummary(
            weekStart: week, lastDay: days[6], goals: goals, done: done, workouts: workouts,
            expenses: (waiting + paid).sorted { $0.paidAt > $1.paidAt },
            spentByDay: days.map { day in
                DayTotal(day: day, spent: paid.filter { weeks.calendar.isDate($0.paidAt, inSameDayAs: day) }.compactMap(\.amount).reduce(0, +))
            },
            carriedOver: result.carriedOver, earned: workouts.reduce(0) { $0 + $1.amount },
            spent: paid.compactMap(\.amount).reduce(0, +), balance: result.balance,
            bonusIsOn: Self.goalsAreMet(goals, done: done)
        )
    }

    private func earned(inWeekOf date: Date) -> Agorot {
        let week = weeks.weekStart(of: date)
        return Self.total(entries.filter { weeks.weekStart(of: $0.workout.startedAt) == week }, goals: goals(at: date))
    }

    /// Goes through the week in the order the workouts were done, not uploaded,
    /// so the order of uploads can't change what the week is worth.
    static func counted(_ entries: [Entry], goals: Goals) -> [CountedWorkout] {
        var done: [WorkoutKind: Int] = [:]
        return entries.sorted { $0.workout.startedAt < $1.workout.startedAt }.map { entry in
            let kind = entry.workout.kind
            let bonus = goals[kind] > 0 && goalsAreMet(goals, done: done)
            done[kind, default: 0] += 1
            return CountedWorkout(workout: entry.workout, amount: amount(entry, bonus: bonus), hasBonus: bonus)
        }
    }

    private static func total(_ entries: [Entry], goals: Goals) -> Agorot {
        counted(entries, goals: goals).reduce(0) { $0 + $1.amount }
    }

    /// With no goals at all there is nothing to go beyond, so no bonus.
    static func goalsAreMet(_ goals: Goals, done: [WorkoutKind: Int]) -> Bool {
        WorkoutKind.allCases.contains { goals[$0] > 0 } && WorkoutKind.allCases.allSatisfy { done[$0, default: 0] >= goals[$0] }
    }

    /// Rounds once, to the nearest agora, after applying the bonus of 3/2.
    private static func amount(_ entry: Entry, bonus: Bool) -> Agorot {
        var top: Int, bottom = 1
        switch (entry.workout.kind, entry.pay.run) {
        case (.strength, _): top = entry.pay.strength
        case (.run, .fixed(let agorot)): top = agorot
        case (.run, .perKilometer(let agorot)): top = agorot * (entry.workout.distanceMeters ?? 0); bottom = 1000
        }
        if bonus { top *= 3; bottom *= 2 }
        return (top * 2 + bottom) / (bottom * 2)
    }

    private func balance(at now: Date) -> (carriedOver: Agorot, balance: Agorot) {
        var events: [(date: Date, change: Agorot)] = expenses.compactMap { expense in expense.amount.map { (expense.paidAt, -$0) } }
        // Each upload is credited when it happens, with what it added to its week.
        var uploaded: [Date: [Entry]] = [:]
        for entry in entries.sorted(by: { $0.uploadedAt < $1.uploadedAt }) {
            let week = weeks.weekStart(of: entry.workout.startedAt), goals = goals(at: week)
            let before = Self.total(uploaded[week, default: []], goals: goals)
            uploaded[week, default: []].append(entry)
            events.append((entry.uploadedAt, Self.total(uploaded[week, default: []], goals: goals) - before))
        }
        events = events.filter { $0.date <= now }.sorted { $0.date < $1.date }

        var balance = 0
        let thisWeek = weeks.weekStart(of: now)
        var carriedOver: Agorot?
        var week = weeks.weekStart(of: events.first?.date ?? now)
        func endWeek() {
            let end = weeks.nextWeekStart(after: week)
            if policy(at: end) == .clearAtWeekEnd { balance = max(0, balance) }
            week = end
        }
        for event in events {
            while weeks.weekStart(of: event.date) > week { endWeek() }
            if week == thisWeek, carriedOver == nil { carriedOver = balance }
            if event.change < 0, policy(at: event.date) == .stopAtZero {
                balance = max(min(balance, 0), balance + event.change)
            } else {
                balance += event.change
            }
        }
        while thisWeek > week { endWeek() }
        return (carriedOver ?? balance, balance)
    }
}
