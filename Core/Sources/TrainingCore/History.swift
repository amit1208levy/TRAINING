import Foundation

/// A day in the history of workouts.
public struct WorkoutDay: Equatable, Identifiable, Sendable {
    /// Midnight at the start of the day.
    public let day: Date
    public let workouts: Int
    /// What the day's workouts added to the balance.
    public let earned: Agorot
    public var id: Date { day }
}

/// The weeks behind this one, for the cards on the week screen. Only facts
/// already in the ledger: nothing here changes what a workout is worth.
public struct History: Equatable, Sendable {
    /// Seven days for each of the last weeks, this week included, oldest first.
    /// The days of this week still to come are there too, with nothing in them.
    public let days: [WorkoutDay]
    /// Weeks in a row in which both goals were met. This week joins the streak
    /// once its goals are met; until then the streak runs up to last week.
    public let streak: Int
    /// What the workouts done this calendar month added to the balance.
    public let earnedThisMonth: Agorot
}

extension Ledger {
    public func history(weeks count: Int = 4, now: Date) -> History {
        let counted = countedByWeek(now: now)
        let thisWeek = weeks.weekStart(of: now)

        var shown = [thisWeek]
        while shown.count < count { shown.insert(weeks.weekStart(before: shown[0]), at: 0) }
        let days = shown.flatMap { week in
            weeks.days(ofWeekStarting: week).map { day in
                let done = counted[week, default: []].filter { weeks.calendar.isDate($0.workout.startedAt, inSameDayAs: day) }
                return WorkoutDay(day: day, workouts: done.count, earned: done.reduce(0) { $0 + $1.amount })
            }
        }

        // Every week of the streak has a workout in it, so it can't be longer than this.
        var streak = goalsAreMet(inWeekStarting: thisWeek, counted) ? 1 : 0
        var week = weeks.weekStart(before: thisWeek)
        for _ in 0..<counted.count {
            guard goalsAreMet(inWeekStarting: week, counted) else { break }
            streak += 1
            week = weeks.weekStart(before: week)
        }

        let calendar = weeks.calendar
        let earnedThisMonth = counted.values.joined()
            .filter { calendar.isDate($0.workout.startedAt, equalTo: now, toGranularity: .month) }
            .reduce(0) { $0 + $1.amount }

        return History(days: days, streak: streak, earnedThisMonth: earnedThisMonth)
    }

    /// The workouts uploaded by `now`, worked out week by week with that week's goals.
    private func countedByWeek(now: Date) -> [Date: [CountedWorkout]] {
        let byWeek = Dictionary(grouping: entries.filter { $0.uploadedAt <= now }) { weeks.weekStart(of: $0.workout.startedAt) }
        return Dictionary(uniqueKeysWithValues: byWeek.map { week, entries in (week, Self.counted(entries, goals: goals(at: week))) })
    }

    private func goalsAreMet(inWeekStarting week: Date, _ counted: [Date: [CountedWorkout]]) -> Bool {
        let done = Dictionary(grouping: counted[week, default: []]) { $0.workout.kind }.mapValues(\.count)
        return Self.goalsAreMet(goals(at: week), done: done)
    }
}
