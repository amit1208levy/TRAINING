import Foundation

/// One week in the charts that open from the cards on the week screen.
public struct WeekPoint: Equatable, Identifiable, Sendable {
    public let weekStart: Date
    public let goals: Goals
    public let done: [WorkoutKind: Int]
    public let earned: Agorot
    public let spent: Agorot
    /// At the end of the week, or now for this week. Can be below zero.
    public let balance: Agorot
    public let goalsAreMet: Bool
    public let isThisWeek: Bool
    public var id: Date { weekStart }
}

/// One calendar month in the charts.
public struct MonthPoint: Equatable, Identifiable, Sendable {
    /// Midnight at the start of the month's first day.
    public let monthStart: Date
    public let workouts: Int
    /// What the month's workouts added to the balance.
    public let earned: Agorot
    public let spent: Agorot
    public var id: Date { monthStart }
}

extension Ledger {
    /// The last `count` weeks, this one included, oldest first. Each is worked out
    /// as it stood at its end, by the same rules as the week screen.
    public func weekPoints(count: Int = 8, now: Date) -> [WeekPoint] {
        let thisWeek = weeks.weekStart(of: now)
        var starts = [thisWeek]
        while starts.count < max(1, count) { starts.insert(weeks.weekStart(before: starts[0]), at: 0) }
        return starts.map { week in
            let isThisWeek = week == thisWeek
            // The last moment of a past week.
            let moment = isThisWeek ? now : weeks.nextWeekStart(after: week).addingTimeInterval(-0.001)
            let summary = summary(now: moment)
            return WeekPoint(
                weekStart: week, goals: summary.goals, done: summary.done, earned: summary.earned,
                spent: summary.spent, balance: summary.balance, goalsAreMet: summary.bonusIsOn, isThisWeek: isThisWeek
            )
        }
    }

    /// The last `count` calendar months, this one included, oldest first.
    public func monthPoints(count: Int = 6, now: Date) -> [MonthPoint] {
        let calendar = weeks.calendar
        guard let thisMonth = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        let byWeek = Dictionary(grouping: entries.filter { $0.uploadedAt <= now }) { weeks.weekStart(of: $0.workout.startedAt) }
        let counted = byWeek.flatMap { week, entries in Self.counted(entries, goals: goals(at: week)) }
        let paid = expenses.filter { $0.paidAt <= now }

        return (0..<max(1, count)).reversed().compactMap { back in
            guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth) else { return nil }
            let workouts = counted.filter { calendar.isDate($0.workout.startedAt, equalTo: start, toGranularity: .month) }
            let spent = paid.filter { calendar.isDate($0.paidAt, equalTo: start, toGranularity: .month) }.compactMap(\.amount)
            return MonthPoint(
                monthStart: start, workouts: workouts.count,
                earned: workouts.reduce(0) { $0 + $1.amount }, spent: spent.reduce(0, +)
            )
        }
    }
}
