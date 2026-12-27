import XCTest
@testable import TrainingCore

final class LedgerFileTests: XCTestCase {
    private var folder = URL(fileURLWithPath: "/")
    private var file: LedgerFile { LedgerFile(in: folder.appendingPathComponent("new folder")) }
    private var path: URL { folder.appendingPathComponent("new folder/ledger.json") }

    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func sample() throws -> Ledger {
        let now = Date(timeIntervalSinceReferenceDate: 820_000_000.123)
        var ledger = Ledger(goals: Goals(run: 2, strength: 1), pay: PayRules(run: .perKilometer(500), strength: 4000), policy: .clearAtWeekEnd)
        try ledger.add(Workout(kind: .run, startedAt: now, distanceMeters: 10_010), now: now)
        ledger.add(Expense(paidAt: now, merchant: "קפה \"הפינה\"", amountText: "12.90 ₪"))
        ledger.add(Expense(paidAt: now, merchant: nil, amountText: "US$5.00"))
        ledger.setGoals(Goals(run: 3, strength: 0), now: now)
        return ledger
    }

    func testSaveAndLoad() throws {
        XCTAssertNil(try file.load(), "nothing was saved yet")
        var ledger = try sample()
        try file.save(ledger)
        XCTAssertEqual(try file.load(), ledger)
        ledger.setPay(PayRules(run: .fixed(100), strength: 100))
        try file.save(ledger)
        XCTAssertEqual(try file.load(), ledger, "a second save replaces the first")
    }

    func testUnreadableFileIsNotAFirstUse() throws {
        try file.save(sample())
        let good = try Data(contentsOf: path)
        let newer = String(decoding: good, as: UTF8.self).replacingOccurrences(of: "\"version\":1", with: "\"version\":2")
        for bad in [Data(), Data("{}".utf8), good.dropLast(10), Data(newer.utf8)] {
            try bad.write(to: path)
            XCTAssertThrowsError(try file.load()) { XCTAssertEqual($0 as? LedgerFile.Problem, .unreadable) }
            XCTAssertEqual(try Data(contentsOf: path), bad, "it must stay as it was")
        }

        try file.setAside()
        XCTAssertNil(try file.load())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: path.deletingLastPathComponent().path).count, 1, "the old file is kept")
    }

    func testFailedSaveIsReported() throws {
        try Data().write(to: folder) // a file where the folder should be
        XCTAssertThrowsError(try file.save(sample())) { XCTAssertEqual($0 as? LedgerFile.Problem, .notSaved) }
    }
}
