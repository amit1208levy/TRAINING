import XCTest
@testable import TrainingCore

final class DayPartTests: XCTestCase {
    func testEveryHourHasItsLight() {
        let hours = Dictionary(grouping: 0..<24) { DayPart(hour: $0) }
        XCTAssertEqual(hours[.morning], Array(5...9))
        XCTAssertEqual(hours[.noon], Array(10...15))
        XCTAssertEqual(hours[.evening], Array(16...19))
        XCTAssertEqual(hours[.night], [0, 1, 2, 3, 4, 20, 21, 22, 23])
    }
}
