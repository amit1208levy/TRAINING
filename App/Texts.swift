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

extension WeekSummary {
    /// What is left before workouts pay one and a half times: "אחרי עוד ריצה אחת".
    var bonusNote: String {
        if bonusIsOn { return "על כל אימון נוסף" }
        let left = WorkoutKind.allCases.compactMap { kind -> String? in
            let count = goals[kind] - done[kind, default: 0]
            return count > 0 ? kind.count(count) : nil
        }
        guard let first = left.first else { return "אין יעד השבוע" }
        guard left.count > 1 else { return "אחרי עוד \(first)" }
        // "ו-2", but "ואימון".
        let and = left[1].first?.isNumber == true ? "ו-" : "ו"
        return "אחרי עוד \(first) \(and)\(left[1])"
    }

    /// "3 תשלומים, אחד בלי סכום"
    var paymentsNote: String {
        let thisWeek = expenses.filter { $0.paidAt >= weekStart }.count
        let missing = expenses.filter { $0.amount == nil }.count
        switch (thisWeek, missing) {
        case (0, 0): return "עוד אין תשלומים השבוע"
        case (0, 1): return "תשלום אחד בלי סכום"
        case (0, _): return "\(missing) תשלומים בלי סכום"
        default:
            let payments = thisWeek == 1 ? "תשלום אחד" : "\(thisWeek) תשלומים"
            switch missing {
            case 0: return payments
            case 1: return "\(payments), אחד בלי סכום"
            default: return "\(payments), \(missing) בלי סכום"
            }
        }
    }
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
