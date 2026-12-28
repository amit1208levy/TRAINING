#if DEBUG
import Foundation
import TrainingCore

/// Made-up workouts and payments, for the screenshots of the screens
/// (UITests/ScreenshotTests.swift). Only in builds for testing: the builds
/// for TestFlight are made without it.
enum SampleData {
    /// The part of the day given with -light, to see the screens in every light.
    static var light: DayPart? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let option = arguments.firstIndex(of: "-light"), option + 1 < arguments.count else { return nil }
        return DayPart(rawValue: arguments[option + 1])
    }

    /// A run that was just read from a screenshot, when the app was opened with
    /// -sampleWorkout, or one of last week with -sampleOldWorkout. The simulator
    /// has no screenshots from Strava to choose.
    static func workout(now: Date) -> Workout? {
        let arguments = ProcessInfo.processInfo.arguments
        let thisWeek = WeekCalendar().weekStart(of: now)
        let start: Date
        if arguments.contains("-sampleWorkout") {
            start = max(thisWeek, now.addingTimeInterval(-3600))
        } else if arguments.contains("-sampleOldWorkout") {
            start = thisWeek.addingTimeInterval(-3600)
        } else {
            return nil
        }
        return Workout(kind: .run, startedAt: start, distanceMeters: 5000)
    }

    /// The screenshots are taken in a simulator with no iCloud, so the friends
    /// are made up there too: a group with -sampleData, none without it.
    static var isOffline: Bool { ProcessInfo.processInfo.arguments.contains("-offline") }

    /// A group of four, this week halfway through, for the screenshots.
    static func friends(now: Date) -> FriendsGroup? {
        guard ProcessInfo.processInfo.arguments.contains("-sampleData") else { return nil }
        let weeks = WeekCalendar()
        let calendar = weeks.calendar
        let thisWeek = weeks.weekStart(of: now)
        func passed(_ part: Double) -> Date {
            thisWeek.addingTimeInterval((now.timeIntervalSince(thisWeek) * part / 60).rounded(.down) * 60)
        }
        func lastWeek(_ day: Int, _ hour: Int) -> Date {
            let start = calendar.date(byAdding: .day, value: day - 7, to: thisWeek) ?? thisWeek
            return calendar.date(bySettingHour: hour, minute: 15, second: 0, of: start) ?? start
        }
        func friend(_ id: String, _ name: String, goals: Goals, streak: Int, _ workouts: [SharedWorkout]) -> Member? {
            let done = Dictionary(grouping: workouts.filter { $0.startedAt >= thisWeek }) { $0.kind }.mapValues(\.count)
            let met = WorkoutKind.allCases.allSatisfy { done[$0, default: 0] >= goals[$0] }
            return SharedProgress(name: name, weekStart: thisWeek, goals: goals, goalsAreMet: met, streak: streak,
                                  workouts: workouts, updatedAt: now).map { Member(id: id, progress: $0, isMe: false) }
        }
        let me = ledger(now: now).sharedProgress(name: "דניאל", now: now).map { Member(id: "me", progress: $0, isMe: true) }
        let members = [
            me,
            friend("noa", "נועה", goals: Goals(run: 2, strength: 1), streak: 6, [
                SharedWorkout(kind: .run, startedAt: lastWeek(1, 6), distanceMeters: 7200),
                SharedWorkout(kind: .run, startedAt: passed(0.15), distanceMeters: 8400),
                SharedWorkout(kind: .strength, startedAt: passed(0.5)),
                SharedWorkout(kind: .run, startedAt: passed(0.85), distanceMeters: 5100),
            ]),
            friend("yoav", "יואב", goals: Goals(run: 3, strength: 0), streak: 1, [
                SharedWorkout(kind: .run, startedAt: lastWeek(4, 19), distanceMeters: 10_000),
                SharedWorkout(kind: .run, startedAt: passed(0.4), distanceMeters: 12_300),
            ]),
            friend("maya", "מאיה", goals: Goals(run: 1, strength: 2), streak: 0, [
                SharedWorkout(kind: .strength, startedAt: passed(0.65)),
            ]),
        ].compactMap { $0 }
        return FriendsGroup(members: members, weeks: weeks)
    }

    /// A file with the sample data in a new folder, when the app was opened with
    /// -sampleData. The data on the device is not touched.
    static func file() -> LedgerFile? {
        guard ProcessInfo.processInfo.arguments.contains("-sampleData") else { return nil }
        let file = LedgerFile(in: FileManager.default.temporaryDirectory.appendingPathComponent("sample-\(UUID().uuidString)"))
        try? file.save(ledger(now: .now))
        return file
    }

    /// Three weeks with both goals met, and this week halfway there.
    static func ledger(now: Date) -> Ledger {
        let weeks = WeekCalendar()
        let calendar = weeks.calendar
        let thisWeek = weeks.weekStart(of: now)
        var ledger = Ledger(weeks: weeks, plan: BudgetPlan())

        func day(_ day: Int, ofWeek week: Int, at hour: Int, _ minute: Int) -> Date {
            let start = calendar.date(byAdding: .day, value: 7 * week + day, to: thisWeek) ?? thisWeek
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: start) ?? start
        }
        /// A moment in the part of this week that has passed: 0.5 is halfway from its start to now.
        func passed(_ part: Double) -> Date {
            thisWeek.addingTimeInterval((now.timeIntervalSince(thisWeek) * part / 60).rounded(.down) * 60)
        }
        func workout(_ kind: WorkoutKind, _ date: Date, meters: Int? = nil) {
            let workout = Workout(kind: kind, startedAt: date, distanceMeters: meters)
            _ = try? ledger.add(workout, now: min(now, date.addingTimeInterval(3600)))
        }
        func payment(_ merchant: String, _ date: Date, _ amount: Agorot?) {
            ledger.add(Expense(paidAt: date, merchant: merchant, amount: amount))
        }

        for week in -3 ... -1 {
            workout(.run, day(1, ofWeek: week, at: 7, 10), meters: 5200 + 900 * (week + 3))
            workout(.strength, day(2, ofWeek: week, at: 18, 30))
            workout(.run, day(4, ofWeek: week, at: 6, 45), meters: 8100)
            payment("סופר השכונה", day(3, ofWeek: week, at: 19, 5), 4890 - 600 * (week + 3))
            payment("בית הקפה", day(5, ofWeek: week, at: 9, 20), 1450)
        }
        // A run beyond both goals, at one and a half times.
        workout(.run, day(5, ofWeek: -1, at: 7, 0), meters: 4000)

        workout(.run, passed(0.2), meters: 6400)
        workout(.strength, passed(0.55))
        payment("סופר השכונה", passed(0.35), 2450)
        payment("בית הקפה", passed(0.7), 1290)
        // Arrived from Shortcuts without an amount.
        payment("המאפייה", passed(0.9), nil)
        // Paid in Bit, and typed in by hand.
        if let bit = Expense(paidAt: passed(0.6), title: "פיצה עם חברים", amount: 3000, method: .bit) {
            ledger.addTyped(bit, now: now)
        }
        return ledger
    }
}
#endif
