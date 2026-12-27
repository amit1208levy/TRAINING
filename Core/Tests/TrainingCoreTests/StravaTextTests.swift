import XCTest
@testable import TrainingCore

/// Positions follow real screenshots, with the icons that were read as letters.
/// The names and places are made up.
final class StravaTextTests: XCTestCase {
    private let calendar = WeekCalendar(timeZone: TimeZone(identifier: "Asia/Jerusalem")!).calendar

    private func at(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    /// Positions in a 920 by 2000 image, as measured from the top left corner.
    private func line(_ text: String, _ x: Double, _ y: Double, _ width: Double, _ height: Double = 30) -> TextLine {
        TextLine(text, left: x / 920, top: y / 2000, width: width / 920, height: height / 2000)
    }

    private func run(sport: String = "Run", date: String = "December 18, 2026 at 6:07 AM · Springfield,",
                     title: String = "Morning Run", distance: String = "10.01 km") -> [TextLine] {
        [
            line("21:54 N", 99, 53, 141, 46), line(sport, 425, 175, 70, 36),
            line("Added to your Year In Sport", 178, 283, 370), line("See the highlights you've collected so far", 178, 324, 530),
            line("Dana Example", 174, 460, 162), line("C", 37, 456, 109, 109),
            line(date, 174, 507, 578), line("North District", 220, 540, 160),
            line(title, 38, 640, 286, 46), line("Your fastest 10K ever!", 165, 802, 302),
            line("Distance", 199, 940, 98, 26), line("Avg Pace", 620, 940, 102, 26),
            line(distance, 166, 984, 164, 32), line("5:53 /km", 593, 984, 157, 32),
            line("Moving Time", 179, 1068, 139, 26), line("Elevation Gain", 593, 1068, 157, 26),
            line("58:58", 196, 1112, 103, 32), line("68 m", 628, 1112, 86, 32),
        ]
    }

    private func gym(sport: String = "Weight Training", date: String = "December 24, 2026 at 8:10 PM") -> [TextLine] {
        [
            line("21:55 9", 99, 55, 139, 44), line(sport, 319, 175, 282, 36),
            line("Dana Example", 174, 308, 162), line("C", 37, 304, 109, 109), line(date, 174, 352, 353, 37),
            line("Evening Weight Training", 38, 480, 555, 46),
            line("Elapsed Time", 174, 751, 148, 26), line("Volume", 631, 751, 82, 26),
            line("42:39", 197, 795, 102, 32), line("3,161 kg", 596, 795, 151, 32),
        ]
    }

    private func read(_ lines: [TextLine], capturedOn: Date? = nil) -> StravaText {
        StravaText(lines: lines, capturedOn: capturedOn, calendar: calendar)
    }

    // MARK: The two layouts

    func testReadsRun() throws {
        let screenshot = read(run())
        XCTAssertTrue(screenshot.isComplete)
        XCTAssertEqual(try screenshot.workout(), Workout(kind: .run, startedAt: at(2026, 12, 18, 6, 7), distanceMeters: 10_010))
    }

    func testReadsStrength() throws {
        let screenshot = read(gym())
        XCTAssertTrue(screenshot.isComplete)
        XCTAssertEqual(try screenshot.workout(), Workout(kind: .strength, startedAt: at(2026, 12, 24, 20, 10)))
    }

    func testOrderOfLinesDoesNotMatter() {
        XCTAssertEqual(read(run().reversed()), read(run()))
        XCTAssertEqual(read(gym().reversed()), read(gym()))
    }

    // MARK: Dates

    func testDateFormats() {
        let evening = at(2026, 12, 24, 20, 10)
        for text in ["December 24, 2026 at 8:10 PM", "Dec 24, 2026 at 8:10 PM", "DECEMBER 24 2026 at 8:10PM", "December 24, 2026 at 8.10 p.m.",
                     "December 24. 2026 at 8:10 PM", "December24,2026 at8:10 PM", "24December2026 at 20:10",
                     "24 December 2026 at 20:10", "24 Dec 2026, 20:10", "Decernber 24, 2026 at 8:10 PM · Amsterdam", "December 24, 2026 at 20:10 Amsterdam"] {
            XCTAssertEqual(read(gym(date: text)).startedAt, evening, text)
        }
        XCTAssertEqual(read(gym(date: "January 1, 2027 at 12:05 AM")).startedAt, at(2027, 1, 1, 0, 5))
        XCTAssertEqual(read(gym(date: "January 1, 2027 at 12:05 PM")).startedAt, at(2027, 1, 1, 12, 5))
        XCTAssertEqual(read(gym(date: "1 January 2027 at 06:07")).startedAt, at(2027, 1, 1, 6, 7))
    }

    func testUnclearDatesAreNotGuessed() {
        for text in ["December 24, 2026", "8:10 PM", "December 24, 2026 at 8:10", "February 31, 2026 at 8:10 PM", "December 24, 2026 at 20:10 PM",
                     "December 24, 2026 at 8:75 PM", "December 24, 2026 at 24:10", "Decade 24, 1026 at 8:10 PM", "Smarch 24, 2026 at 8:10 PM", ""] {
            let screenshot = read(gym(date: text))
            XCTAssertNil(screenshot.startedAt, text)
            XCTAssertFalse(screenshot.isComplete, text)
            XCTAssertThrowsError(try screenshot.workout(), text) { XCTAssertEqual($0 as? ScreenshotProblem, .noWorkoutDate) }
        }
    }

    func testWrappedDate() {
        var lines = gym(date: "December 24, 2026 at")
        lines.insert(line("8:10 PM · Springfield", 220, 390, 260), at: 4)
        XCTAssertEqual(read(lines).startedAt, at(2026, 12, 24, 20, 10))
        XCTAssertEqual(read(lines).kind, .strength)
    }

    /// "Today" is the day of the screenshot, not of the upload. Otherwise the
    /// same screenshot would count again every day.
    func testRelativeDaysUseTheDayOfTheScreenshot() {
        XCTAssertEqual(read(gym(date: "Today at 8:10 PM"), capturedOn: at(2026, 12, 24, 23, 59)).startedAt, at(2026, 12, 24, 20, 10))
        XCTAssertEqual(read(gym(date: "Yesterday at 8:10 PM"), capturedOn: at(2027, 1, 1, 0, 1)).startedAt, at(2026, 12, 31, 20, 10))
        let unknown = read(gym(date: "Today at 8:10 PM"))
        XCTAssertTrue(unknown.isComplete, "reading the image again would not help")
        XCTAssertThrowsError(try unknown.workout()) { XCTAssertEqual($0 as? ScreenshotProblem, .unknownCaptureDay) }
    }

    func testExactDateIgnoresTheDayOfTheScreenshot() {
        XCTAssertEqual(read(gym(), capturedOn: at(2027, 5, 1)).startedAt, at(2026, 12, 24, 20, 10))
    }

    // MARK: Sport

    func testSports() {
        for sport in ["Run", "RUN", "Trail Run", "Virtual Run"] { XCTAssertEqual(read(run(sport: sport)).kind, .run, sport) }
        XCTAssertEqual(read(gym(sport: "WeightTraining")).kind, .strength)
    }

    /// The buttons beside the title are sometimes read as letters.
    func testIconsBesideTheSport() {
        for sport in ["< Run •••", "Vv Run W", "o Run [)) (--"] { XCTAssertEqual(read(run(sport: sport)).kind, .run, sport) }
        XCTAssertEqual(read(gym(sport: "< Weight Training ...")).kind, .strength)
    }

    func testOtherSportsDoNotCountWhateverTheirTitle() {
        for sport in ["Walk", "Ride", "Yoga", "Running", ""] {
            let screenshot = read(run(sport: sport, title: "Run"))
            XCTAssertNil(screenshot.kind, sport)
            XCTAssertNil(screenshot.distanceMeters, sport)
            XCTAssertThrowsError(try screenshot.workout()) { XCTAssertEqual($0 as? ScreenshotProblem, .unknownKind) }
        }
    }

    // MARK: Distance

    func testDistances() {
        for (text, meters) in [("10.01 km", 10_010), ("8.5 km", 8500), ("5 km", 5000), ("0.80km", 800), ("42,20 KM", 42_200), ("100.00 km", 100_000)] {
            XCTAssertEqual(read(run(distance: text)).distanceMeters, meters, text)
        }
        for text in ["6.22 mi", "5:53 /km", "5:53 km", "1001", "10.012 km", "km", "-5 km"] {
            let screenshot = read(run(distance: text))
            XCTAssertNil(screenshot.distanceMeters, text)
            XCTAssertFalse(screenshot.isComplete, text)
            XCTAssertNoThrow(try screenshot.workout(), "a fixed amount does not need the distance")
        }
    }

    func testDistanceComesOnlyFromItsPlace() {
        XCTAssertEqual(read(run(title: "20 km")).distanceMeters, 10_010)
        XCTAssertNil(read(run().filter { $0.text != "10.01 km" }).distanceMeters, "a missing value must not be taken from another row")
        XCTAssertNil(read(run().filter { $0.text != "Distance" }).distanceMeters)
        XCTAssertNil(read(gym() + [line("Distance", 199, 940, 98), line("5.00 km", 166, 984, 164)]).distanceMeters, "strength has no distance")
    }

    // MARK: Reading twice

    func testSecondReadingFillsWhatTheFirstMissed() {
        for missing in ["Run", "December 18, 2026 at 6:07 AM · Springfield,", "Distance", "10.01 km"] {
            let first = run().filter { $0.text != missing }
            XCTAssertFalse(read(first).isComplete, missing)
            XCTAssertEqual(read(first + run()), read(run()), missing)
        }
        XCTAssertEqual(read(run() + run(distance: "70.07 km")).distanceMeters, 10_010, "the first reading wins")
    }

    func testNothingToRead() {
        XCTAssertThrowsError(try read([]).workout()) { XCTAssertEqual($0 as? ScreenshotProblem, .noWorkoutDate) }
    }
}
