import Foundation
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

    /// "ריצה אחת", "2 אימוני כוח"
    fileprivate func count(_ count: Int) -> String {
        switch self {
        case .run: count == 1 ? "ריצה אחת" : "\(count) ריצות"
        case .strength: count == 1 ? "אימון כוח אחד" : "\(count) אימוני כוח"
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

extension PayRules {
    /// "20 ₪ לק״מ", "100 ₪"
    func text(for kind: WorkoutKind) -> String {
        switch (kind, run) {
        case (.strength, _): shekels(strength)
        case (.run, .fixed(let amount)): shekels(amount)
        case (.run, .perKilometer(let amount)): "\(shekels(amount)) לק״מ"
        }
    }
}

extension BudgetPlan.Split {
    var title: String {
        switch self {
        case .even: "אותו סכום לכל אימון"
        case .halves: "חצי לריצות, חצי לכוח"
        case .little: "קצת יותר"
        case .more: "יותר"
        case .much: "הרבה יותר"
        }
    }
}

extension WeekSummary {
    /// "1 מתוך 2"
    func count(for kind: WorkoutKind) -> String {
        let done = done[kind, default: 0], goal = goals[kind]
        if goal > 0 { return "\(done) מתוך \(goal)" }
        return done > 0 ? "\(done), בלי יעד" : "בלי יעד"
    }

    /// What is left of a goal, in words.
    func note(for kind: WorkoutKind) -> String {
        let left = goals[kind] - done[kind, default: 0]
        if goals[kind] == 0 { return "בלי יעד השבוע" }
        if bonusIsOn { return kind == .run ? "ריצה נוספת מזכה פי 1.5" : "אימון נוסף מזכה פי 1.5" }
        if left <= 0 { return "הושלם" }
        let isLast = WorkoutKind.allCases.allSatisfy { $0 == kind || done[$0, default: 0] >= goals[$0] }
        if left == 1, isLast { return kind == .run ? "אחריה מקבלים פי 1.5" : "אחריו מקבלים פי 1.5" }
        return kind.left(left)
    }

    /// When workouts start to pay one and a half times: "פי 1.5 אחרי עוד ריצה אחת".
    var bonusNote: String {
        if bonusIsOn { return "פי 1.5 על כל אימון נוסף" }
        let left = WorkoutKind.allCases.map { (kind: $0, count: goals[$0] - done[$0, default: 0]) }.filter { $0.count > 0 }
        guard let first = left.first else { return "אין יעד השבוע" }
        if left.count == 1 { return "פי 1.5 אחרי עוד \(first.kind.count(first.count))" }
        return "פי 1.5 אחרי עוד \(left.reduce(0) { $0 + $1.count }) אימונים"
    }
}

extension WeekSummary {
    /// How far the goals are, for the top of the week screen: "עוד 2 אימונים ליעד".
    var goalNote: String {
        let left = WorkoutKind.allCases.reduce(0) { $0 + max(0, goals[$1] - done[$1, default: 0]) }
        if WorkoutKind.allCases.allSatisfy({ goals[$0] == 0 }) { return "אין יעד השבוע" }
        if left == 0 { return "היעד הושלם" }
        return left == 1 ? "עוד אימון אחד ליעד" : "עוד \(left) אימונים ליעד"
    }

    /// What was spent out of what there was to spend this week: "הוצאת 37 ₪ מתוך 262 ₪".
    var spentNote: String {
        "הוצאת \(shekels(spent)) מתוך \(shekels(max(0, carriedOver + earned)))"
    }
}

extension PaymentMethod {
    var title: String {
        switch self {
        case .bit: "ביט"
        case .cash: "מזומן"
        case .transfer: "העברה בנקאית"
        case .card: "כרטיס אשראי"
        case .other: "אחר"
        }
    }
}

extension AlertKind {
    var title: String {
        switch self {
        case .overspend: "חריגה מהתקציב"
        case .goalsOutOfReach: "יעד שכבר לא יושלם"
        case .reminder: "תזכורת ביום חמישי"
        }
    }

    var note: String {
        switch self {
        case .overspend: "מיד כשהוצאה גדולה ממה שנשאר"
        case .goalsOutOfReach: "ב-19:00, כשנשארו בשבוע פחות ימים מהאימונים שחסרים"
        case .reminder: "ב-19:00, אם היעד עוד לא הושלם"
        }
    }
}

/// "עוד אימון אחד", "עוד 3 אימונים"
func workoutsLeft(_ count: Int) -> String {
    count == 1 ? "עוד אימון אחד" : "עוד \(count) אימונים"
}

extension History {
    /// "9 ימים עם אימון"
    var activeDaysNote: String {
        let count = days.filter { $0.workouts > 0 }.count
        return count == 1 ? "יום אחד עם אימון" : "\(count) ימים עם אימון"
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
