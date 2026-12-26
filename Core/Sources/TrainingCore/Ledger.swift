import Foundation

public enum WorkoutRejection: Error, Equatable, Sendable {
    case alreadyCounted
    case notThisWeek
    case inTheFuture
    case missingDistance
    case invalidDistance
}

public struct WeekSummary: Equatable, Sendable {
    public let weekStart: Date
    public let goals: Goals
    public let done: [WorkoutKind: Int]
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

    public static let maxDistanceMeters = 300_000

    public let weeks: WeekCalendar
    public private(set) var pay: PayRules
    public private(set) var entries: [Entry] = []
    public private(set) var expenses: [Expense] = []
    private(set) var goalChanges: [GoalChange]
    private(set) var policyChanges: [PolicyChange]

    public init(weeks: WeekCalendar = WeekCalendar(), goals: Goals, pay: PayRules, policy: OverspendPolicy = .goNegative) {
        self.weeks = weeks
        self.pay = pay
        goalChanges = [GoalChange(from: .distantPast, goals: goals)]
        policyChanges = [PolicyChange(from: .distantPast, policy: policy)]
    }

    // MARK: Settings

    public func goals(at date: Date) -> Goals {
        let week = weeks.weekStart(of: date)
        return goalChanges.last { $0.from <= week }?.goals ?? goalChanges[0].goals
    }

    /// Takes effect next week, so a goal can't be lowered midweek to reach the bonus.
    public mutating func setGoals(_ goals: Goals, now: Date) {
        let from = weeks.nextWeekStart(after: now)
        goalChanges.removeAll { $0.from >= from }
        if goalChanges.last?.goals != goals { goalChanges.append(GoalChange(from: from, goals: goals)) }
    }

    /// Applies to workouts uploaded from now on.
    public mutating func setPay(_ pay: PayRules) { self.pay = pay }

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
            } else if case .perKilometer = pay.run {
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
        entries.append(Entry(workout: workout, uploadedAt: now, pay: pay))
        return earned(inWeekOf: now) - before
    }

    public func preview(_ workout: Workout, now: Date) throws -> WorkoutPreview {
        var copy = self
        let amount = try copy.add(workout, now: now)
        let usual = Self.amount(Entry(workout: workout, uploadedAt: now, pay: pay), bonus: false)
        return WorkoutPreview(
            amount: amount,
            completesGoals: copy.summary(now: now).bonusIsOn && !summary(now: now).bonusIsOn,
            hasBonus: amount > usual
        )
    }

    // MARK: Expenses

    public mutating func add(_ expense: Expense) { expenses.append(expense) }

    /// Fills in or corrects an amount. Returns false if the amount is not valid.
    @discardableResult
    public mutating func setAmount(_ amount: Agorot, forExpense id: UUID) -> Bool {
        guard Expense.isValid(amount), let index = expenses.firstIndex(where: { $0.id == id }) else { return false }
        expenses[index].amount = amount
        return true
    }

    // MARK: Results

    public func summary(now: Date) -> WeekSummary {
        let week = weeks.weekStart(of: now), next = weeks.nextWeekStart(after: now)
        let current = entries.filter { $0.uploadedAt <= now && weeks.weekStart(of: $0.workout.startedAt) == week }
        let goals = goals(at: now)
        let done = Dictionary(uniqueKeysWithValues: WorkoutKind.allCases.map { kind in
            (kind, current.filter { $0.workout.kind == kind }.count)
        })
        let spent = expenses.filter { $0.paidAt >= week && $0.paidAt < next && $0.paidAt <= now }.compactMap(\.amount).reduce(0, +)
        let result = balance(at: now)
        return WeekSummary(
            weekStart: week, goals: goals, done: done, carriedOver: result.carriedOver,
            earned: Self.total(current, goals: goals), spent: spent, balance: result.balance,
            bonusIsOn: Self.goalsAreMet(goals, done: done)
        )
    }

    private func earned(inWeekOf date: Date) -> Agorot {
        let week = weeks.weekStart(of: date)
        return Self.total(entries.filter { weeks.weekStart(of: $0.workout.startedAt) == week }, goals: goals(at: date))
    }

    /// Goes through the week in the order the workouts were done, not uploaded,
    /// so the order of uploads can't change what the week is worth.
    private static func total(_ entries: [Entry], goals: Goals) -> Agorot {
        var done: [WorkoutKind: Int] = [:]
        var sum = 0
        for entry in entries.sorted(by: { $0.workout.startedAt < $1.workout.startedAt }) {
            let kind = entry.workout.kind
            let bonus = goals[kind] > 0 && goalsAreMet(goals, done: done)
            sum += amount(entry, bonus: bonus)
            done[kind, default: 0] += 1
        }
        return sum
    }

    /// With no goals at all there is nothing to go beyond, so no bonus.
    private static func goalsAreMet(_ goals: Goals, done: [WorkoutKind: Int]) -> Bool {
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
