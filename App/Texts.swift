import TrainingCore

extension WorkoutKind {
    var title: String { self == .run ? "ריצה" : "כוח" }
    var icon: String { self == .run ? "figure.run" : "dumbbell.fill" }

    /// "נשארו 2 ריצות"
    fileprivate func left(_ count: Int) -> String {
        switch self {
        case .run: count == 1 ? "נשארה ריצה אחת" : "נשארו \(count) ריצות"
        case .strength: count == 1 ? "נשאר אימון אחד" : "נשארו \(count) אימונים"
        }
    }
}

extension Workout {
    /// "ריצה, 10 ק״מ"
    var title: String {
        switch kind {
        case .run: distanceMeters.map { "ריצה, \(kilometers($0))" } ?? "ריצה"
        case .strength: "אימון כוח"
        }
    }
}

extension Goals {
    /// "2 פעמים"
    func text(for kind: WorkoutKind) -> String {
        switch self[kind] {
        case 0: "בלי יעד"
        case 1: "פעם אחת"
        case let count: "\(count) פעמים"
        }
    }
}

extension WeekSummary {
    /// The line under a goal.
    func note(for kind: WorkoutKind) -> String {
        let left = goals[kind] - done[kind, default: 0]
        if goals[kind] == 0 { return "בלי יעד השבוע" }
        if bonusIsOn { return kind == .run ? "ריצה נוספת מזכה פי 1.5" : "אימון נוסף מזכה פי 1.5" }
        if left <= 0 { return "הושלם" }
        let isLast = WorkoutKind.allCases.allSatisfy { $0 == kind || done[$0, default: 0] >= goals[$0] }
        if left == 1, isLast { return kind == .run ? "אחריה מקבלים פי 1.5" : "אחריו מקבלים פי 1.5" }
        return kind.left(left)
    }
}

extension OverspendPolicy {
    var title: String {
        switch self {
        case .goNegative: "היתרה יורדת למינוס"
        case .clearAtWeekEnd: "המינוס נמחק בסוף השבוע"
        case .stopAtZero: "היתרה נעצרת באפס"
        }
    }
}
