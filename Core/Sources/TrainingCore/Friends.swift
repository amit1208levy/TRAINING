import Foundation

// MARK: What a member shares

/// A workout as the group sees it: no money, no screenshot.
public struct SharedWorkout: Codable, Equatable, Sendable {
    /// Longer than anyone runs at once; a larger number was not typed by a person.
    public static let maxDistanceMeters = 300_000

    public let kind: WorkoutKind
    public let startedAt: Date
    public let distanceMeters: Int?

    public init(kind: WorkoutKind, startedAt: Date, distanceMeters: Int? = nil) {
        self.kind = kind
        self.startedAt = startedAt
        self.distanceMeters = kind == .run ? distanceMeters.flatMap { (1...Self.maxDistanceMeters).contains($0) ? $0 : nil } : nil
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(kind: try values.decode(WorkoutKind.self, forKey: .kind),
                  startedAt: try values.decode(Date.self, forKey: .startedAt),
                  distanceMeters: try values.decodeIfPresent(Int.self, forKey: .distanceMeters))
    }
}

/// What a member of the group shares about themselves: their name, their
/// goals, their streak and their workouts of the last weeks. Budget, money and
/// payments never leave the phone.
///
/// Others write it, so everything is checked again when it is read.
public struct SharedProgress: Codable, Equatable, Sendable {
    public static let maxNameLength = 24
    /// Four weeks of workouts are enough for the feed and the boards.
    public static let weeksShared = 4
    static let maxWorkouts = 4 * 7 * 6
    static let maxStreak = 520

    public let name: String
    /// The week the goals and `goalsAreMet` belong to: the week it was shared in.
    public let weekStart: Date
    public let goals: Goals
    public let goalsAreMet: Bool
    /// Weeks in a row with both goals met, as the member's own week screen shows it.
    public let streak: Int
    /// Oldest first.
    public let workouts: [SharedWorkout]
    public let updatedAt: Date

    /// Nil when the name has nothing to show.
    public init?(name: String, weekStart: Date, goals: Goals, goalsAreMet: Bool, streak: Int, workouts: [SharedWorkout], updatedAt: Date) {
        guard let name = Self.clean(name: name) else { return nil }
        self.name = name
        self.weekStart = weekStart
        self.goals = goals
        self.goalsAreMet = goalsAreMet
        self.streak = min(Self.maxStreak, max(0, streak))
        // A workout after the moment it was shared was not done.
        self.workouts = Array(workouts.filter { $0.startedAt <= updatedAt }.sorted { $0.startedAt < $1.startedAt }.suffix(Self.maxWorkouts))
        self.updatedAt = updatedAt
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let goals = try values.decode(Goals.self, forKey: .goals)
        guard let progress = Self(
            name: try values.decode(String.self, forKey: .name),
            weekStart: try values.decode(Date.self, forKey: .weekStart),
            // Decoding does not go through the checks of `Goals`.
            goals: Goals(run: goals.run, strength: goals.strength),
            goalsAreMet: try values.decode(Bool.self, forKey: .goalsAreMet),
            streak: try values.decode(Int.self, forKey: .streak),
            workouts: Array(try values.decode([SharedWorkout].self, forKey: .workouts).prefix(Self.maxWorkouts * 2)),
            updatedAt: try values.decode(Date.self, forKey: .updatedAt)
        ) else { throw DecodingError.dataCorruptedError(forKey: .name, in: values, debugDescription: "No name") }
        self = progress
    }

    /// The name as it is shown: one line of visible text, nothing hidden in it.
    /// Nil when nothing is left.
    public static func clean(name: String) -> String? {
        let hidden: Set<Unicode.GeneralCategory> = [.control, .format, .lineSeparator, .paragraphSeparator, .privateUse, .unassigned, .surrogate]
        let visible = String(String.UnicodeScalarView(name.unicodeScalars.map { hidden.contains($0.properties.generalCategory) ? " " : $0 }))
        let words = visible.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let short = String(words.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? nil : short
    }

    // The JSON that is stored in iCloud.

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return try encoder.encode(self)
    }

    /// Nil when the data is not a member's progress.
    public static func decoded(from data: Data) -> SharedProgress? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(SharedProgress.self, from: data)
    }
}

extension Ledger {
    /// What this phone shares with the group at `now`. Nil when the name has nothing to show.
    public func sharedProgress(name: String, now: Date) -> SharedProgress? {
        let thisWeek = weeks.weekStart(of: now)
        var first = thisWeek
        for _ in 1..<SharedProgress.weeksShared { first = weeks.weekStart(before: first) }
        let workouts = entries
            .filter { $0.uploadedAt <= now && $0.workout.startedAt >= first && $0.workout.startedAt <= now }
            .map { SharedWorkout(kind: $0.workout.kind, startedAt: $0.workout.startedAt, distanceMeters: $0.workout.distanceMeters) }
        let summary = summary(now: now)
        return SharedProgress(name: name, weekStart: thisWeek, goals: summary.goals,
                              goalsAreMet: Self.goalsAreMet(summary.goals, done: summary.done),
                              streak: history(now: now).streak, workouts: workouts, updatedAt: now)
    }
}

// MARK: The group

/// A member of the group, as this phone sees it.
public struct Member: Equatable, Identifiable, Sendable {
    /// Given by iCloud. The same on every phone.
    public let id: String
    public let progress: SharedProgress
    public let isMe: Bool

    public init(id: String, progress: SharedProgress, isMe: Bool) {
        self.id = id
        self.progress = progress
        self.isMe = isMe
    }
}

/// What the boards of the group compare, in this week.
public enum Contest: String, CaseIterable, Sendable {
    /// How much of their own goals each one did, since everyone's goals differ.
    case goals
    case streak
    /// Kilometres run.
    case distance
    case workouts
}

/// A member's place on a board.
public struct Standing: Equatable, Identifiable, Sendable {
    public let memberID: String
    public let name: String
    public let isMe: Bool
    /// A share from 0 to 1 for goals, weeks for the streak, metres for distance,
    /// a count for workouts. Nil when the member has no goals this week.
    public let value: Double?
    /// 1 is first. Members with the same value share a place. Nil with no value.
    public let place: Int?
    public var id: String { memberID }
}

/// A workout in the group's feed.
public struct FeedItem: Equatable, Identifiable, Sendable {
    public let memberID: String
    public let name: String
    public let isMe: Bool
    public let workout: SharedWorkout
    /// With this workout the member met both goals of the week.
    public let completesGoals: Bool
    public var id: String { "\(memberID)-\(Int(workout.startedAt.timeIntervalSince1970))" }
}

/// The boards and the feed of a group, worked out on each phone from what the
/// members shared. Nothing here changes the money.
public struct FriendsGroup: Equatable, Sendable {
    public let members: [Member]
    public let weeks: WeekCalendar

    public init(members: [Member], weeks: WeekCalendar) {
        // A member who appears twice is counted once, with what they shared last.
        var latest: [String: Member] = [:]
        for member in members where latest[member.id].map({ $0.progress.updatedAt < member.progress.updatedAt }) ?? true {
            latest[member.id] = member
        }
        self.members = latest.values.sorted { ($0.isMe ? 0 : 1, $0.progress.name, $0.id) < ($1.isMe ? 0 : 1, $1.progress.name, $1.id) }
        self.weeks = weeks
    }

    /// Best first. Members with no value come last, by name.
    public func board(_ contest: Contest, now: Date) -> [Standing] {
        let values = members.map { (member: $0, value: value(of: $0, contest, now: now)) }
        let ranked = values.sorted { left, right in
            switch (left.value, right.value) {
            case let (l?, r?) where l != r: return l > r
            case (_?, nil): return true
            case (nil, _?): return false
            default: return (left.member.progress.name, left.member.id) < (right.member.progress.name, right.member.id)
            }
        }
        return ranked.map { item in
            let place = item.value.map { value in 1 + ranked.filter { ($0.value ?? -1) > value }.count }
            return Standing(memberID: item.member.id, name: item.member.progress.name, isMe: item.member.isMe, value: item.value, place: place)
        }
    }

    /// The newest workouts of everyone, newest first.
    public func feed(limit: Int = 30, now: Date) -> [FeedItem] {
        let items = members.flatMap { member in
            let completing = completingWorkout(of: member.progress)
            return member.progress.workouts.filter { $0.startedAt <= now }.map { workout in
                FeedItem(memberID: member.id, name: member.progress.name, isMe: member.isMe, workout: workout,
                         completesGoals: workout == completing)
            }
        }
        return Array(items.sorted { ($0.workout.startedAt, $0.memberID) > ($1.workout.startedAt, $1.memberID) }.prefix(max(0, limit)))
    }

    /// The streak as it stands now. A member who has not opened the app since
    /// last week has not done this week's workouts, and last week ended with
    /// what they shared then.
    public func streak(of progress: SharedProgress, now: Date) -> Int {
        let thisWeek = weeks.weekStart(of: now)
        if progress.weekStart >= thisWeek { return progress.streak }
        if progress.weekStart == weeks.weekStart(before: thisWeek) { return progress.goalsAreMet ? progress.streak : 0 }
        return 0
    }

    private func value(of member: Member, _ contest: Contest, now: Date) -> Double? {
        let progress = member.progress
        let thisWeek = weeks.weekStart(of: now)
        let done = progress.workouts.filter { weeks.weekStart(of: $0.startedAt) == thisWeek && $0.startedAt <= now }
        switch contest {
        case .goals:
            let goals = progress.goals
            let total = goals.run + goals.strength
            guard total > 0 else { return nil }
            let met = WorkoutKind.allCases.reduce(0) { sum, kind in sum + min(goals[kind], done.filter { $0.kind == kind }.count) }
            return Double(met) / Double(total)
        case .streak: return Double(streak(of: progress, now: now))
        case .distance: return Double(done.reduce(0) { $0 + ($1.distanceMeters ?? 0) })
        case .workouts: return Double(done.count)
        }
    }

    /// The workout that met both goals of the week it was shared in, if any.
    private func completingWorkout(of progress: SharedProgress) -> SharedWorkout? {
        let goals = progress.goals
        guard WorkoutKind.allCases.contains(where: { goals[$0] > 0 }) else { return nil }
        var done: [WorkoutKind: Int] = [:]
        for workout in progress.workouts where weeks.weekStart(of: workout.startedAt) == progress.weekStart {
            done[workout.kind, default: 0] += 1
            if Ledger.goalsAreMet(goals, done: done) { return workout }
        }
        return nil
    }
}
