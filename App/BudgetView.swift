import SwiftUI
import TrainingCore

/// The budget and how it is divided, opened from the settings. Every change is saved.
struct BudgetView: View {
    @Environment(Store.self) private var store

    var body: some View {
        ScrollView {
            if case .ready(let ledger) = store.status {
                VStack(alignment: .leading, spacing: 18) {
                    Note(note(ledger))
                        .rise()
                    BudgetSections(plan: Binding { ledger.plan } set: { plan in store.change { $0.setPlan(plan, now: .now) } })
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
            }
        }
        .scrollIndicators(.hidden)
        .bottomBarInset()
        .background(Palette.page)
        .navigationTitle("תקציב ויעדים")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// When a change here starts.
    private func note(_ ledger: Ledger) -> String {
        if ledger.planStartsNow { return "עד האימון הבא, שינוי כאן נכנס לתוקף מיד. אחריו, שינוי יחכה לשבוע הבא." }
        return "שינוי כאן ייכנס לתוקף ב\(ledger.weeks.fullDay(ledger.weeks.nextWeekStart(after: store.now)))."
    }
}

/// The budget, the week's goals, and the ways to divide it that the app suggests.
struct BudgetSections: View {
    @Binding var plan: BudgetPlan
    /// How long the first section waits before it comes up into place.
    var delay = 0.0

    private var hasGoals: Bool { plan.goals.run + plan.goals.strength > 0 }

    private var note: String {
        let start = plan.isByDistance && plan.goals.run > 0 ? "עם ריצות של \(plan.runKilometers) ק״מ" : "כשמשלימים את היעדים"
        let isAll = plan.period == .month || plan.weeklyTotal == plan.weeklyBudget
        let sum = shekels(plan.weeklyTotal) + (isAll ? "" : " מתוך \(shekels(plan.weeklyBudget))")
        return "\(start) מרוויחים \(sum) בשבוע. אימון נוסף מזכה פי\u{A0}1.5, מעבר לתקציב."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            TitledSection("תקציב") {
                amount
                if plan.period == .month {
                    Note("יוצא בערך \(shekels((plan.weeklyBudget + 50) / 100 * 100)) לשבוע.")
                }
            }
            .rise(delay)
            TitledSection("יעד שבועי") { GoalRows(goals: Binding { plan.goals } set: { plan.setGoals($0) }) }
                .rise(delay + 0.05)
            TitledSection("הסכום לריצה") { runPay }
                .rise(delay + 0.1)
            TitledSection(hasGoals && !plan.isShared ? "כמה שווה אימון" : "הצעות לחלוקה") {
                if hasGoals {
                    division
                    Note(note)
                } else {
                    Text("בוחרים לפחות אימון אחד בשבוע, ואז יופיעו כאן הצעות.")
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                        .padding(16)
                        .card()
                }
            }
            .rise(delay + 0.15)
        }
    }

    private var amount: some View {
        VStack(spacing: 8) {
            PillPicker(
                label: "תקציב לשבוע או לחודש",
                selection: Binding { plan.period } set: { plan.setPeriod($0) },
                options: [("שבועי", .week), ("חודשי", .month)]
            )
            Stepping(
                title: "תקציב", value: shekels(plan.amount),
                less: .init(label: "תקציב קטן יותר", isPossible: plan.amount > plan.period.allowed.lowerBound) { plan.stepAmount(up: false) },
                more: .init(label: "תקציב גדול יותר", isPossible: plan.amount < plan.period.allowed.upperBound) { plan.stepAmount(up: true) }
            ) {
                BigAmount(amount: plan.amount)
                Spacer(minLength: 4)
            }
            .padding(.leading, 4)
        }
        .padding(12)
        .hero()
    }

    private var runPay: some View {
        VStack(spacing: 2) {
            PillPicker(
                label: "איך מחשבים את הסכום לריצה",
                selection: Binding { plan.isByDistance } set: { plan.setByDistance($0) },
                options: [("סכום קבוע", false), ("לפי מרחק", true)]
            )
            if plan.isByDistance {
                let allowed = BudgetPlan.allowedRunKilometers, length = plan.runKilometers
                StepperRow(
                    title: "אורך ריצה רגילה", value: "\(length) ק״מ",
                    less: .init(label: "ריצה קצרה יותר", isPossible: length > allowed.lowerBound) { plan.setRunKilometers(length - 1) },
                    more: .init(label: "ריצה ארוכה יותר", isPossible: length < allowed.upperBound) { plan.setRunKilometers(length + 1) }
                )
                .padding(.leading, 4)
            }
        }
        .padding(12)
        .card()
    }

    // MARK: Dividing

    private var division: some View {
        VStack(spacing: 0) {
            if plan.isShared {
                VStack(alignment: .leading, spacing: 10) {
                    Text("מה שווה לך יותר?")
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, 4)
                        .accessibilityHidden(true)
                    PillPicker(
                        label: "מה שווה לך יותר?",
                        selection: Binding { plan.preferred } set: { plan.prefer($0) },
                        options: [("ריצה", .run), ("אותו דבר", nil), ("כוח", .strength)]
                    )
                }
                .padding(12)
                ForEach(plan.suggestions, id: \.split) { suggestion in
                    RowDivider()
                    ChoiceRow(title: suggestion.split.title, isOn: plan.isUsing(suggestion)) {
                        plan = suggestion
                    } details: {
                        BudgetBar(plan: suggestion)
                        BudgetAmounts(plan: suggestion)
                    }
                }
                RowDivider()
                VStack(spacing: 0) {
                    ChoiceRow(title: "סכום אחר", isOn: plan.hasOwnAmounts, hasTint: false) { plan.useOwnAmounts() }
                    if plan.hasOwnAmounts { amounts }
                }
                .background(plan.hasOwnAmounts ? Palette.chosen : Color.clear)
            } else {
                amounts
            }
        }
        .card(Palette.payCard, edge: Palette.gold.opacity(0.12))
        .clipShape(.rect(cornerRadius: 22))
    }

    /// The amounts one by one. Changing one changes the other, so the total stays
    /// within the budget. With only one kind of goal there is nothing to change.
    private var amounts: some View {
        VStack(spacing: 0) {
            let run = plan.isByDistance ? plan.kilometer : plan.run
            if plan.isByDistance { row("ריצה של \(plan.runKilometers) ק״מ", plan.run) }
            if plan.isShared {
                StepperRow(
                    title: plan.isByDistance ? "קילומטר" : "ריצה", value: shekels(run), isMoney: true, fill: Palette.payRaised,
                    less: .init(label: "פחות כסף לריצות", isPossible: plan.run > plan.runRange.lowerBound) { plan.stepRun(up: false) },
                    more: .init(label: "יותר כסף לריצות", isPossible: plan.run < plan.runRange.upperBound) { plan.stepRun(up: true) }
                )
                StepperRow(
                    title: "אימון כוח", value: shekels(plan.strength), isMoney: true, fill: Palette.payRaised,
                    less: .init(label: "פחות כסף לאימוני כוח", isPossible: plan.strength > plan.strengthRange.lowerBound) {
                        plan.stepStrength(up: false)
                    },
                    more: .init(label: "יותר כסף לאימוני כוח", isPossible: plan.strength < plan.strengthRange.upperBound) {
                        plan.stepStrength(up: true)
                    }
                )
            } else {
                row(plan.isByDistance ? "קילומטר" : "ריצה", run)
                row("אימון כוח", plan.strength)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 12)
    }

    private func row(_ title: String, _ amount: Agorot) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            Text(shekels(amount))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.gold)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}

/// How many workouts of each kind to do in a week.
private struct GoalRows: View {
    @Binding var goals: Goals

    var body: some View {
        VStack(spacing: 0) {
            row(.run)
            RowDivider(inset: 40)
            row(.strength)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .card()
    }

    private func row(_ kind: WorkoutKind) -> some View {
        let count = goals[kind]
        return StepperRow(
            title: kind.title, value: goals.text(for: kind), kind: kind,
            less: .init(label: kind == .run ? "פחות ריצות" : "פחות אימוני כוח", isPossible: count > Goals.allowed.lowerBound) {
                set(kind, count - 1)
            },
            more: .init(label: kind == .run ? "יותר ריצות" : "יותר אימוני כוח", isPossible: count < Goals.allowed.upperBound) {
                set(kind, count + 1)
            }
        )
    }

    private func set(_ kind: WorkoutKind, _ count: Int) {
        goals = kind == .run ? Goals(run: count, strength: goals.strength) : Goals(run: goals.run, strength: count)
    }
}

/// The week's budget as a thin bar, cut into one piece for each workout.
private struct BudgetBar: View {
    private static let gap: CGFloat = 2

    let plan: BudgetPlan

    var body: some View {
        GeometryReader { area in
            let count = plan.goals.run + plan.goals.strength
            let point = max(0, area.size.width - Self.gap * CGFloat(count - 1)) / CGFloat(max(1, plan.weeklyTotal))
            HStack(spacing: Self.gap) {
                ForEach(WorkoutKind.allCases, id: \.self) { kind in
                    ForEach(0..<plan.goals[kind], id: \.self) { _ in
                        kind.tone.frame(width: point * CGFloat(kind == .run ? plan.run : plan.strength))
                    }
                }
            }
        }
        .frame(height: 8)
        .clipShape(.capsule)
        .animation(.snappy, value: plan)
        .accessibilityHidden(true)
    }
}

/// What a run, a kilometer and a strength workout are worth. Side by side, or
/// one below the other when the text is large.
private struct BudgetAmounts: View {
    let plan: BudgetPlan

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { columns }
            VStack(alignment: .leading, spacing: 6) { columns }
        }
    }

    @ViewBuilder private var columns: some View {
        column("ריצה", plan.run, .run)
        if plan.isByDistance { column("קילומטר", plan.kilometer) }
        column("כוח", plan.strength, .strength)
    }

    private func column(_ title: String, _ amount: Agorot, _ kind: WorkoutKind? = nil) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 5) {
                if let kind {
                    Circle()
                        .fill(kind.tone)
                        .frame(width: 8, height: 8)
                }
                Text(title)
            }
            .font(.caption)
            .foregroundStyle(Palette.muted)
            Text(shekels(amount))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
