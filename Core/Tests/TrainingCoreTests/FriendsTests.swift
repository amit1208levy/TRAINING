import XCTest
@testable import TrainingCore

/// Weeks run Sunday to Saturday. 20 December 2026 is a Sunday.
final class FriendsTests: XCTestCase {
    private let weeks = WeekCalendar(firstWeekday: 1, timeZone: TimeZone(identifier: "Asia/Jerusalem")!)

    private func at(_ day: Int, _ hour: Int = 12, month: Int = 12) -> Date {
        weeks.calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private func run(_ date: Date, _ meters: Int? = 5000) -> SharedWorkout { SharedWorkout(kind: .run, startedAt: date, distanceMeters: meters) }
    private func gym(_ date: Date) -> SharedWorkout { SharedWorkout(kind: .strength, startedAt: date) }

    private func progress(_ name: String, goals: Goals = Goals(run: 2, strength: 1), met: Bool = false, streak: Int = 0,
                          week: Int = 20, _ workouts: [SharedWorkout], updated: Date? = nil) -> SharedProgress {
        SharedProgress(name: name, weekStart: at(week, 0), goals: goals, goalsAreMet: met, streak: streak,
                       workouts: workouts, updatedAt: updated ?? at(23, 20))!
    }

    private func member(_ id: String, _ progress: SharedProgress, me: Bool = false) -> Member {
        Member(id: id, progress: progress, isMe: me)
    }

    // MARK: What is shared

    func testSharesOnlyWorkoutsGoalsAndStreak() throws {
        var ledger = Ledger(weeks: weeks, goals: Goals(run: 1, strength: 1), pay: PayRules(run: .fixed(4000), strength: 2000))
        try ledger.add(Workout(kind: .run, startedAt: at(20, month: 11), distanceMeters: 7000), now: at(20, 13, month: 11)) // too old
        try ledger.add(Workout(kind: .run, startedAt: at(13), distanceMeters: 6000), now: at(13, 13))
        try ledger.add(Workout(kind: .strength, startedAt: at(14)), now: at(14, 13))
        try ledger.add(Workout(kind: .run, startedAt: at(20), distanceMeters: 8000), now: at(20, 13))
        ledger.add(Expense(paidAt: at(21), merchant: "קפה", amount: 1500))

        let shared = try XCTUnwrap(ledger.sharedProgress(name: "  דנה  ", now: at(21, 18)))
        XCTAssertEqual(shared.name, "דנה")
        XCTAssertEqual(shared.weekStart, at(20, 0))
        XCTAssertEqual(shared.goals, Goals(run: 1, strength: 1))
        XCTAssertFalse(shared.goalsAreMet)
        XCTAssertEqual(shared.streak, 1, "last week met both goals")
        XCTAssertEqual(shared.workouts, [run(at(13), 6000), gym(at(14)), run(at(20), 8000)])

        // Nothing about money is in what goes to iCloud.
        let text = try XCTUnwrap(String(data: shared.encoded(), encoding: .utf8))
        for word in ["קפה", "amount", "pay", "balance", "merchant"] { XCTAssertFalse(text.contains(word), word) }
        XCTAssertEqual(SharedProgress.decoded(from: try shared.encoded()), shared)
    }

    func testNames() {
        XCTAssertEqual(SharedProgress.clean(name: "דנה\n כהן\u{202E}"), "דנה כהן")
        XCTAssertEqual(SharedProgress.clean(name: String(repeating: "א", count: 40))?.count, SharedProgress.maxNameLength)
        for empty in ["", "   ", "\u{200F}\u{202E}", "\n\t"] { XCTAssertNil(SharedProgress.clean(name: empty), empty.debugDescription) }
        XCTAssertNil(Ledger(weeks: weeks, goals: Goals(run: 1, strength: 1), pay: PayRules(run: .fixed(1), strength: 1)).sharedProgress(name: " ", now: at(21)))
    }

    /// What another phone wrote is checked as it is read.
    func testWhatOthersWroteIsChecked() throws {
        let json = """
        {"name":"\\u202Eיוסי","weekStart":0,"goals":{"run":99,"strength":-3},"goalsAreMet":true,"streak":99999,
         "workouts":[{"kind":"run","startedAt":10,"distanceMeters":9000000},{"kind":"strength","startedAt":20,"distanceMeters":5000},
                     {"kind":"run","startedAt":999999999999}],
         "updatedAt":100}
        """
        let progress = try XCTUnwrap(SharedProgress.decoded(from: Data(json.utf8)))
        XCTAssertEqual(progress.name, "יוסי")
        XCTAssertEqual(progress.goals, Goals(run: 14, strength: 0))
        XCTAssertEqual(progress.streak, 520)
        XCTAssertEqual(progress.workouts.map(\.distanceMeters), [nil, nil], "a workout after the moment it was shared is dropped")
        XCTAssertNil(SharedProgress.decoded(from: Data(#"{"name":" ","weekStart":0,"goals":{"run":1,"strength":1},"goalsAreMet":true,"streak":1,"workouts":[],"updatedAt":0}"#.utf8)))
        XCTAssertNil(SharedProgress.decoded(from: Data("not json".utf8)))
        XCTAssertNil(SharedProgress.decoded(from: Data(#"{"name":"x","kind":"walk"}"#.utf8)))
    }

    // MARK: Boards

    private func group() -> FriendsGroup {
        FriendsGroup(members: [
            // Two runs out of two and no gym yet: 2 of 3.
            member("me", progress("אני", streak: 3, [run(at(13)), run(at(20), 8000), run(at(21), 4200)]), me: true),
            // Everything: 3 of 3, and the most workouts.
            member("dana", progress("דנה", met: true, streak: 5, [run(at(20), 3000), gym(at(21)), run(at(22), 2000), gym(at(23))])),
            // Goals of their own: 1 of 1.
            member("yossi", progress("יוסי", goals: Goals(run: 0, strength: 1), met: true, streak: 1, [gym(at(22))])),
            // No goals at all.
            member("noa", progress("נועה", goals: Goals(run: 0, strength: 0), [run(at(22), 12_000)])),
        ], weeks: weeks)
    }

    func testGoalsBoardComparesEveryoneWithTheirOwnGoals() {
        let board = group().board(.goals, now: at(23, 21))
        XCTAssertEqual(board.map(\.name), ["דנה", "יוסי", "אני", "נועה"])
        XCTAssertEqual(board.map(\.value), [1, 1, 2.0 / 3, nil])
        XCTAssertEqual(board.map(\.place), [1, 1, 3, nil], "the same share is the same place")
        XCTAssertEqual(board.first { $0.isMe }?.memberID, "me")
    }

    func testOtherBoards() {
        let g = group(), now = at(23, 21)
        XCTAssertEqual(g.board(.distance, now: now).map(\.memberID), ["me", "noa", "dana", "yossi"])
        XCTAssertEqual(g.board(.distance, now: now).map(\.value), [12_200, 12_000, 5000, 0])
        XCTAssertEqual(g.board(.workouts, now: now).map(\.value), [4, 2, 1, 1])
        XCTAssertEqual(g.board(.workouts, now: now).map(\.place), [1, 2, 3, 3])
        XCTAssertEqual(g.board(.streak, now: now).map(\.value), [5, 3, 1, 0])
    }

    /// Workouts of last week and workouts still to come in the shared list do not count this week.
    func testBoardsCountOnlyThisWeekSoFar() {
        let g = FriendsGroup(members: [member("a", progress("א", [run(at(19), 9000), run(at(21), 1000), run(at(23, 18), 500)]))], weeks: weeks)
        XCTAssertEqual(g.board(.distance, now: at(22)).first?.value, 1000)
        XCTAssertEqual(g.board(.distance, now: at(27, 9)).first?.value, 0, "a new week starts from nothing")
    }

    /// A member who stopped opening the app keeps their streak only while it can still be true.
    func testStreakOfAMemberWhoDidNotShareSince() {
        let g = FriendsGroup(members: [], weeks: weeks)
        let metLastWeek = progress("א", met: true, streak: 4, week: 13, [])
        let notMetLastWeek = progress("ב", met: false, streak: 4, week: 13, [])
        XCTAssertEqual(g.streak(of: metLastWeek, now: at(22)), 4)
        XCTAssertEqual(g.streak(of: notMetLastWeek, now: at(22)), 0)
        XCTAssertEqual(g.streak(of: metLastWeek, now: at(29)), 0, "a whole week went by with nothing shared")
        XCTAssertEqual(g.streak(of: progress("ג", streak: 2, [], updated: at(21)), now: at(22)), 2)
    }

    func testAMemberAppearsOnce() {
        let old = member("dana", progress("דנה", [run(at(20))], updated: at(20, 20)))
        let new = member("dana", progress("דנה כהן", [run(at(20)), run(at(21))], updated: at(21, 20)))
        let g = FriendsGroup(members: [new, old], weeks: weeks)
        XCTAssertEqual(g.members.map(\.progress.name), ["דנה כהן"])
    }

    // MARK: Feed

    func testFeedIsNewestFirstAndMarksTheWorkoutThatMetTheGoals() {
        let feed = group().feed(limit: 5, now: at(23, 21))
        XCTAssertEqual(feed.map(\.name), ["דנה", "יוסי", "נועה", "דנה", "אני"])
        XCTAssertEqual(feed.map(\.workout.startedAt), [at(23), at(22), at(22), at(22), at(21)])
        // Dana met both goals with the second run, before the second gym.
        XCTAssertEqual(feed.filter(\.completesGoals).map(\.id), ["yossi-\(Int(at(22).timeIntervalSince1970))", "dana-\(Int(at(22).timeIntervalSince1970))"])
        XCTAssertFalse(feed.contains { $0.name == "נועה" && $0.completesGoals }, "no goals, nothing to complete")
    }

    func testFeedLeavesOutWhatIsStillToCome() {
        let g = FriendsGroup(members: [member("a", progress("א", [run(at(21)), run(at(23, 18))]))], weeks: weeks)
        XCTAssertEqual(g.feed(now: at(22)).count, 1)
    }
}
