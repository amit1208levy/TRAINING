import Foundation

/// A line of text found in a screenshot. Its place is in fractions of the
/// image's size, measured from the top left corner.
public struct TextLine: Equatable, Sendable {
    public let text: String
    let left, right, top, bottom: Double

    public init(_ text: String, left: Double, top: Double, width: Double, height: Double) {
        self.text = text
        self.left = left
        self.right = left + width
        self.top = top
        self.bottom = top + height
    }

    var middle: Double { (top + bottom) / 2 }
}

public enum ScreenshotProblem: Error, Equatable, Sendable {
    case unreadableImage
    case noWorkoutDate
    /// The date is written as "Today", and nothing says when that was.
    case unknownCaptureDay
    case unknownKind
}

/// Finds the workout in the text of a Strava activity screen, in English.
///
/// Titles and names are written by people, so only text in its expected place
/// is used: the sport is above the date, and the distance is below its label.
public struct StravaText: Equatable, Sendable {
    public let kind: WorkoutKind?
    public let startedAt: Date?
    public let distanceMeters: Int?
    private let hasUnknownDay: Bool

    /// - Parameters:
    ///   - lines: Lines found more than once are fine; the first readable one is used.
    ///   - capturedOn: Any time on the day the screenshot was taken, if known.
    public init(lines: [TextLine], capturedOn: Date?, calendar: Calendar) {
        let stamps = lines.compactMap { line in Self.timestamp(in: line, of: lines).map { (line: line, stamp: $0) } }
        let stamp = stamps.first
        startedAt = stamp?.stamp.date(capturedOn: capturedOn, calendar: calendar)
        hasUnknownDay = stamp?.stamp.isRelative == true && capturedOn == nil

        let header = lines.filter { line in stamp.map { line.middle < $0.line.top } ?? false }
        kind = header.sorted { $0.top < $1.top }.lazy.compactMap { Self.kind(named: $0.text) }.first
        distanceMeters = kind == .run ? Self.distance(in: lines) : nil
    }

    /// False when reading the image again in another way might find more.
    public var isComplete: Bool {
        (startedAt != nil || hasUnknownDay) && kind != nil && (kind != .run || distanceMeters != nil)
    }

    public func workout() throws -> Workout {
        guard let startedAt else { throw hasUnknownDay ? ScreenshotProblem.unknownCaptureDay : .noWorkoutDate }
        guard let kind else { throw ScreenshotProblem.unknownKind }
        return Workout(kind: kind, startedAt: startedAt, distanceMeters: distanceMeters)
    }

    // MARK: Sport

    /// Strava has many more sports. Only the ones that are clearly a run or
    /// a strength workout count. Words of one or two letters are the buttons
    /// beside the title, misread.
    private static func kind(named text: String) -> WorkoutKind? {
        let words = text.lowercased().split { !$0.isLetter }.map(String.init).filter { $0.count > 2 }
        switch words.joined() {
        case "run", "trailrun", "virtualrun": return .run
        case "weighttraining": return .strength
        default: return nil
        }
    }

    // MARK: Distance

    private static func distance(in lines: [TextLine]) -> Int? {
        let labels = lines.filter { $0.text.lowercased().filter(\.isLetter) == "distance" }
        return labels.sorted { $0.top < $1.top }.lazy.compactMap { label in
            row(below: label, in: lines).lazy.compactMap { meters($0.text) }.first
        }.first
    }

    /// "10.01 km" is 10010.
    private static func meters(_ text: String) -> Int? {
        let pattern = #/\s*(\d{1,3})(?:[.,](\d{1,2}))?\s*km\s*/#.ignoresCase()
        guard let match = text.wholeMatch(of: pattern), let whole = Int(match.1) else { return nil }
        let fraction = match.2.map { $0.count == 1 ? $0 + "0" : $0 } ?? "00"
        return whole * 1000 + (Int(fraction) ?? 0) * 10
    }

    // MARK: Date

    private struct Timestamp {
        enum Day { case daysBeforeCapture(Int), exact(year: Int, month: Int, day: Int) }
        let day: Day
        let hour: Int
        let minute: Int

        var isRelative: Bool { if case .daysBeforeCapture = day { return true } else { return false } }

        func date(capturedOn: Date?, calendar: Calendar) -> Date? {
            var parts = DateComponents(hour: hour, minute: minute)
            switch day {
            case .exact(let year, let month, let day):
                (parts.year, parts.month, parts.day) = (year, month, day)
            case .daysBeforeCapture(let days):
                guard let capturedOn, let date = calendar.date(byAdding: .day, value: -days, to: capturedOn) else { return nil }
                let day = calendar.dateComponents([.year, .month, .day], from: date)
                (parts.year, parts.month, parts.day) = (day.year, day.month, day.day)
            }
            // `date(from:)` turns 31 February into 3 March; such a date was misread.
            guard let date = calendar.date(from: parts),
                  calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date) == parts else { return nil }
            return date
        }
    }

    private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]

    /// Large text sizes wrap the date, so the row below is read with it, unless
    /// that row holds a whole date: then it is the one, and this line is not.
    private static func timestamp(in line: TextLine, of lines: [TextLine]) -> Timestamp? {
        if let whole = timestamp(line.text) { return whole }
        return row(below: line, in: lines).lazy.filter { timestamp($0.text) == nil }.compactMap { timestamp(line.text + " " + $0.text) }.first
    }

    /// "December 24, 2026 at 8:10 PM", "24 December 2026 at 20:10", "Today at 8:10 PM".
    /// Reading sometimes loses a space, as in "June 12,2026".
    private static func timestamp(_ text: String) -> Timestamp? {
        let pattern = #/
            \b (?: (today|yesterday)
                 | ([a-z]{3}) [a-z]* \.? \s* (\d{1,2}) (?: [.,] \s* | \s+ ) (20\d{2})
                 | (\d{1,2}) \s* ([a-z]{3}) [a-z]* [.,]? \s* (20\d{2}) )
            \D{1,6} (\d{1,2}) [:.] (\d{2}) (?! \d ) (?: \s* ([ap]) \.? \s? m \b )?
        /#.ignoresCase()
        guard let match = text.firstMatch(of: pattern) else { return nil }
        let (_, relative, month1, day1, year1, day2, month2, year2, hourText, minuteText, half) = match.output

        let day: Timestamp.Day
        if let relative {
            day = .daysBeforeCapture(relative.lowercased() == "today" ? 0 : 1)
        } else {
            guard let month = months.firstIndex(of: (month1 ?? month2 ?? "").lowercased()),
                  let number = Int(day1 ?? day2 ?? ""), let year = Int(year1 ?? year2 ?? "") else { return nil }
            day = .exact(year: year, month: month + 1, day: number)
        }

        guard var hour = Int(hourText), let minute = Int(minuteText), minute < 60 else { return nil }
        if let half {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (half.lowercased() == "p" ? 12 : 0)
        } else if hourText.count == 1 || hour > 23 {
            // "8:10" that lost its AM or PM could be either, so it is not used.
            return nil
        }
        return Timestamp(day: day, hour: hour, minute: minute)
    }

    // MARK: Layout

    /// The closest row of text below a line, in the same column.
    private static func row(below line: TextLine, in lines: [TextLine]) -> [TextLine] {
        let below = lines.filter { $0.middle > line.bottom && $0.left < line.right && $0.right > line.left }
        guard let nearest = below.min(by: { $0.top < $1.top }) else { return [] }
        return below.filter { $0.middle < nearest.bottom }
    }
}
