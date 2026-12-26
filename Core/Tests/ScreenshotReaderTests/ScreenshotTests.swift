#if canImport(Vision)
import CoreText
import ImageIO
import TrainingCore
import UniformTypeIdentifiers
import Vision
import XCTest
@testable import ScreenshotReader

/// Reads drawn images laid out like Strava's screens. No real screenshot is
/// kept here, because they show names and places.
final class ScreenshotTests: XCTestCase {
    private let weeks = WeekCalendar(timeZone: TimeZone(identifier: "Asia/Jerusalem")!)
    private let levels: [VNRequestTextRecognitionLevel] = [.accurate, .fast]

    private func at(month: Int = 12, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        weeks.calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    // MARK: Drawing

    private enum Place { case left(Double), center(Double) }
    private struct Label { let text: String; let place: Place; let y: Double; let size: Double; var bold = false; var gray = false }

    private func run(date: String, distance: String) -> [Label] {
        [
            Label(text: "21:54", place: .left(98), y: 88, size: 38, bold: true),
            Label(text: "Run", place: .center(460), y: 206, size: 38, bold: true),
            Label(text: "Added to your Year In Sport", place: .left(178), y: 307, size: 28, bold: true),
            Label(text: "Dana Example", place: .left(174), y: 484, size: 28, bold: true),
            Label(text: "\(date) · Springfield,", place: .left(220), y: 530, size: 25, gray: true),
            Label(text: "North District", place: .left(220), y: 563, size: 25, gray: true),
            Label(text: "Morning Run", place: .left(38), y: 680, size: 50, bold: true),
            Label(text: "Your fastest 10K ever!", place: .left(165), y: 826, size: 28, bold: true),
            Label(text: "Distance", place: .center(248), y: 961, size: 25, gray: true),
            Label(text: "Avg Pace", place: .center(671), y: 961, size: 25, gray: true),
            Label(text: distance, place: .center(248), y: 1013, size: 38, bold: true),
            Label(text: "5:53 /km", place: .center(671), y: 1013, size: 38, bold: true),
            Label(text: "Moving Time", place: .center(248), y: 1089, size: 25, gray: true),
            Label(text: "Elevation Gain", place: .center(671), y: 1089, size: 25, gray: true),
            Label(text: "58:58", place: .center(248), y: 1141, size: 38, bold: true),
            Label(text: "68 m", place: .center(671), y: 1141, size: 38, bold: true),
        ]
    }

    private func gym(date: String) -> [Label] {
        [
            Label(text: "21:55", place: .left(98), y: 88, size: 38, bold: true),
            Label(text: "Weight Training", place: .center(460), y: 206, size: 38, bold: true),
            Label(text: "Dana Example", place: .left(174), y: 332, size: 28, bold: true),
            Label(text: date, place: .left(220), y: 379, size: 25, gray: true),
            Label(text: "Evening Weight Training", place: .left(38), y: 519, size: 50, bold: true),
            Label(text: "Elapsed Time", place: .center(248), y: 773, size: 25, gray: true),
            Label(text: "Volume", place: .center(671), y: 773, size: 25, gray: true),
            Label(text: "42:39", place: .center(248), y: 824, size: 38, bold: true),
            Label(text: "3,161 kg", place: .center(671), y: 824, size: 38, bold: true),
        ]
    }

    /// Positions are in a 920 by 2000 image and drawn at the size of an iPhone screen.
    private func draw(_ labels: [Label], dark: Bool = false) throws -> CGImage {
        let scale = 1206.0 / 920
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try XCTUnwrap(CGContext(data: nil, width: 1206, height: 2622, bitsPerComponent: 8, bytesPerRow: 0,
                                              space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        context.setFillColor(gray: dark ? 0 : 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1206, height: 2622))
        for label in labels {
            let font = try XCTUnwrap(CTFontCreateUIFontForLanguage(label.bold ? .emphasizedSystem : .system, label.size * scale, nil))
            let color = CGColor(gray: label.gray ? (dark ? 0.7 : 0.35) : (dark ? 1 : 0), alpha: 1)
            let text = NSAttributedString(string: label.text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ])
            let line = CTLineCreateWithAttributedString(text)
            let x: Double
            switch label.place {
            case .left(let left): x = left * scale
            case .center(let center): x = center * scale - CTLineGetTypographicBounds(line, nil, nil, nil) / 2
            }
            context.textPosition = CGPoint(x: x, y: 2622 - label.y * scale)
            CTLineDraw(line, context)
        }
        return try XCTUnwrap(context.makeImage())
    }

    private enum Stamp { case none, exif(String), xmp(String) }

    private func screenshot(_ labels: [Label], dark: Bool = false, stamp: Stamp = .none) throws -> Screenshot {
        let data = NSMutableData()
        let file = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        let image = try draw(labels, dark: dark)
        switch stamp {
        case .none:
            CGImageDestinationAddImage(file, image, nil)
        case .exif(let date):
            CGImageDestinationAddImage(file, image, [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: date]] as CFDictionary)
        case .xmp(let date):
            let metadata = CGImageMetadataCreateMutable()
            XCTAssertTrue(CGImageMetadataSetValueWithPath(metadata, nil, "photoshop:DateCreated" as CFString, date as CFString))
            CGImageDestinationAddImageAndMetadata(file, image, metadata, nil)
        }
        XCTAssertTrue(CGImageDestinationFinalize(file))
        return try Screenshot(data: data as Data, weeks: weeks)
    }

    private func assertProblem(_ expected: ScreenshotProblem, line: UInt = #line, _ read: () async throws -> Workout) async {
        do {
            let workout = try await read()
            XCTFail("read \(workout)", line: line)
        } catch {
            XCTAssertEqual(error as? ScreenshotProblem, expected, line: line)
        }
    }

    /// A failure shows the text that was found, because without a Mac it can't be repeated.
    private func assertReads(_ labels: [Label], as expected: Workout, dark: Bool, line: UInt = #line) async throws {
        let screenshot = try screenshot(labels, dark: dark)
        // Each level is tested alone, so the second one is known to work when it is needed.
        for level in levels {
            let workout = try? await screenshot.workout(readingWith: [level])
            let found = try Screenshot.lines(in: screenshot.image, level: level).map(\.text).joined(separator: " | ")
            print("DIAG \(workout == expected ? "ok" : "BAD") dark: \(dark) level: \(level.rawValue) read: \(found)")
            if workout != expected {
                XCTFail("dark: \(dark), level: \(level.rawValue), result: \(String(describing: workout)), read: \(found)", line: line)
            }
        }
    }

    // MARK: Tests

    func testReadsRun() async throws {
        let labels = run(date: "December 18, 2026 at 6:07 AM", distance: "10.01 km")
        for dark in [false, true] {
            try await assertReads(labels, as: Workout(kind: .run, startedAt: at(18, 6, 7), distanceMeters: 10_010), dark: dark)
        }
    }

    func testReadsStrength() async throws {
        for dark in [false, true] {
            try await assertReads(gym(date: "December 24, 2026 at 8:10 PM"), as: Workout(kind: .strength, startedAt: at(24, 20, 10)), dark: dark)
        }
    }

    /// Any digit can be misread, so many dates, times and distances are tried.
    func testReadsManyRuns() async throws {
        let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        for (index, month) in months.enumerated() {
            let day = 3 + index * 7 % 26, hour = 1 + index * 5 % 12, minute = (4 + index * 23) % 60, isEvening = index % 2 == 0
            let kilometers = 3 + index, hundredths = index * 37 % 100
            let time = String(format: "%d:%02d %@", hour, minute, isEvening ? "PM" : "AM")
            try await assertReads(
                run(date: "\(month) \(day), 2026 at \(time)", distance: String(format: "%d.%02d km", kilometers, hundredths)),
                as: Workout(kind: .run, startedAt: at(month: index + 1, day, hour % 12 + (isEvening ? 12 : 0), minute), distanceMeters: kilometers * 1000 + hundredths * 10),
                dark: index % 3 == 0
            )
        }
    }

    func testTodayUsesTheDayInTheFile() async throws {
        for stamp in [Stamp.exif("2026:12:24 23:59:59"), .xmp("2026-12-24T23:59:59")] {
            let workout = try await screenshot(gym(date: "Today at 8:10 PM"), stamp: stamp).workout()
            XCTAssertEqual(workout.startedAt, at(24, 20, 10), "\(stamp)")
        }
        let unknown = try screenshot(gym(date: "Today at 8:10 PM"))
        await assertProblem(.unknownCaptureDay) { try await unknown.workout() }
    }

    func testOtherImages() async throws {
        XCTAssertThrowsError(try Screenshot(data: Data("not an image".utf8), weeks: weeks)) {
            XCTAssertEqual($0 as? ScreenshotProblem, .unreadableImage)
        }
        let blank = try screenshot([])
        await assertProblem(.noWorkoutDate) { try await blank.workout() }
    }
}
#endif
