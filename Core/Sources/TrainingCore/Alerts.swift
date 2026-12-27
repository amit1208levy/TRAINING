import Foundation

/// The notifications the app can send. Each can be turned off in the settings.
public enum AlertKind: String, Codable, CaseIterable, Sendable {
    /// A payment took more than was left.
    case overspend
    /// Fewer days are left in the week than workouts missing for the goals.
    case goalsOutOfReach
    /// On Thursday evening, while the goals are not met yet.
    case reminder
}

/// Which notifications are on. All are on until turned off.
public struct AlertSettings: Codable, Equatable, Sendable {
    private var off: Set<AlertKind> = []

    public init() {}

    public subscript(kind: AlertKind) -> Bool {
        get { !off.contains(kind) }
        set { if newValue { off.remove(kind) } else { off.insert(kind) } }
    }
}

/// A notification to schedule on the phone for later.
public struct ScheduledAlert: Equatable, Identifiable, Sendable {
    public let kind: AlertKind
    public let date: Date
    public let weekStart: Date
    /// How many workouts were missing when it was scheduled.
    public let missing: Int
    /// The same week and kind always get the same id, so scheduling again replaces it.
    public var id: String { "\(kind.rawValue)-\(Int(weekStart.timeIntervalSince1970))" }
}

extension Ledger {
    /// The evening alerts go out at this hour.
    public static let alertHour = 19
    /// Thursday, as in `Calendar`, where 1 is Sunday.
    public static let reminderWeekday = 5

    /// Whether a change to the payments, such as a new one or a typed amount, takes
    /// more than was left. Once nothing is left, every further payment does.
    public func overspends(after change: (inout Ledger) -> Void, now: Date) -> Bool {
        var after = self
        change(&after)
        let added = after.totalSpent(by: now) - totalSpent(by: now)
        let left = summary(now: now).balance
        return added > 0 && left >= 0 && added > left
    }

    /// The evening alerts for this week and the next one that are still to come, by
    /// the workouts counted so far. Scheduling them again after every change keeps
    /// them right: one for goals already met is left out.
    public func scheduledAlerts(now: Date, settings: AlertSettings = AlertSettings()) -> [ScheduledAlert] {
        let thisWeek = weeks.weekStart(of: now), nextWeek = weeks.nextWeekStart(after: now)
        let done = summary(now: now).done
        let alerts = alerts(inWeekStarting: thisWeek, done: done) + alerts(inWeekStarting: nextWeek, done: [:])
        return alerts.filter { $0.date > now && settings[$0.kind] }.sorted { $0.date < $1.date }
    }

    private func alerts(inWeekStarting week: Date, done: [WorkoutKind: Int]) -> [ScheduledAlert] {
        let goals = goals(at: week)
        let missing = WorkoutKind.allCases.reduce(0) { $0 + max(0, goals[$1] - done[$1, default: 0]) }
        guard missing > 0 else { return [] }
        let days = weeks.days(ofWeekStarting: week)
        var alerts: [ScheduledAlert] = []

        // At the alert hour a workout can still be done that day, so a day counts
        // while it has not ended. The goals are out of reach once the days left,
        // this one included, are fewer than the workouts missing.
        let lastIndex = days.count - 1
        let firstOutOfReach = max(0, lastIndex + 2 - missing)
        if firstOutOfReach <= lastIndex, let date = evening(of: days[firstOutOfReach]) {
            alerts.append(ScheduledAlert(kind: .goalsOutOfReach, date: date, weekStart: week, missing: missing))
        }
        let calendar = weeks.calendar
        if let thursday = days.first(where: { calendar.component(.weekday, from: $0) == Self.reminderWeekday }),
           let date = evening(of: thursday) {
            alerts.append(ScheduledAlert(kind: .reminder, date: date, weekStart: week, missing: missing))
        }
        return alerts
    }

    private func evening(of day: Date) -> Date? {
        weeks.calendar.date(bySettingHour: Self.alertHour, minute: 0, second: 0, of: day)
    }

    private func totalSpent(by now: Date) -> Agorot {
        expenses.filter { $0.paidAt <= now }.compactMap(\.amount).reduce(0, +)
    }
}
