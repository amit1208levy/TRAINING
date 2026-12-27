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
        ledger.setGoals(Goals(run: 3, strength: 0), from: ledger.weeks.nextWeekStart(after: now))
        return ledger
    }

    func testSaveAndLoad() throws {
        XCTAssertNil(try file.load(), "nothing was saved yet")
        var ledger = try sample()
        try file.save(ledger)
        XCTAssertEqual(try file.load(), ledger)
        ledger.setPlan(BudgetPlan(amount: 120_000, period: .month), now: Date(timeIntervalSinceReferenceDate: 820_100_000))
        try file.save(ledger)
        XCTAssertEqual(try file.load(), ledger, "a second save replaces the first")
    }

    /// Files like this one, from version 1.0.0, are on phones and have to keep opening.
    func testFileFromTheFirstVersion() throws {
        let saved = #"""
        {"version":1,"ledger":{"weeks":{"firstWeekday":1,"timeZoneIdentifier":"Asia\/Jerusalem"},
        "pay":{"strength":4000,"run":{"perKilometer":{"_0":500}}},
        "entries":[{"uploadedAt":819442800,"pay":{"strength":4000,"run":{"perKilometer":{"_0":500}}},"workout":{"kind":"run","startedAt":819435600,"distanceMeters":10000}}],
        "expenses":[{"id":"00000000-0000-0000-0000-000000000001","paidAt":819529200,"merchant":"קפה","amount":1290},{"id":"84B989E8-1B0F-4B80-852C-8097F80040C3","paidAt":819615600,"merchant":"","unreadAmount":"US$5.00"}],
        "goalChanges":[{"from":-63114076800,"goals":{"run":2,"strength":1}},{"from":820015200,"goals":{"run":3,"strength":1}}],
        "policyChanges":[{"from":-63114076800,"policy":"goNegative"},{"from":819619200,"policy":"stopAtZero"}]}}
        """#
        try FileManager.default.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(saved.utf8).write(to: path)

        var ledger = try XCTUnwrap(file.load())
        let summary = ledger.summary(now: Date(timeIntervalSinceReferenceDate: 819_700_000))
        XCTAssertEqual([summary.earned, summary.spent, summary.balance], [5000, 1290, 3710])
        XCTAssertEqual(ledger.expenses.map(\.typedAmount), [nil, nil])
        XCTAssertEqual(ledger.plan, BudgetPlan(goals: Goals(run: 3, strength: 1), pay: PayRules(run: .perKilometer(500), strength: 4000)))

        ledger.setAmount(1800, forExpense: ledger.expenses[1].id)
        ledger.setPlan(BudgetPlan(), now: Date(timeIntervalSinceReferenceDate: 819_700_000))
        try file.save(ledger)
        XCTAssertEqual(try file.load(), ledger)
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
