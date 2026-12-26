import Foundation

/// Splits time into the app's weeks. The time zone is stored, so travelling
/// does not move past workouts into another week.
public struct WeekCalendar: Codable, Equatable, Sendable {
    /// 1 is Sunday, as in `Calendar`.
    public let firstWeekday: Int
    public let timeZoneIdentifier: String

    public init(firstWeekday: Int = 1, timeZone: TimeZone = .current) {
        self.firstWeekday = min(7, max(1, firstWeekday))
        self.timeZoneIdentifier = timeZone.identifier
    }

    public var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: timeZoneIdentifier) ?? .gmt
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    public func weekStart(of date: Date) -> Date {
        let calendar = calendar
        let day = calendar.startOfDay(for: date)
        let back = (calendar.component(.weekday, from: day) - firstWeekday + 7) % 7
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: -back, to: day) ?? day)
    }

    /// Counts calendar days rather than hours, so clock changes do not matter.
    public func nextWeekStart(after date: Date) -> Date {
        let start = weekStart(of: date)
        return calendar.date(byAdding: .day, value: 7, to: start) ?? start.addingTimeInterval(7 * 86_400)
    }
}
