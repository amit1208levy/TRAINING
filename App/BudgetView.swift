import SwiftUI
import TrainingCore

/// The sections of the budget screen: the budget, the week's goals, and the ways
/// to divide it that the app suggests. They go inside a form.
struct BudgetSections: View {
    @Binding var plan: BudgetPlan

    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 40.0

    private var hasGoals: Bool { plan.goals.run + plan.goals.strength > 0 }

    private var note: String {
        guard hasGoals else { return "" }
        let start = plan.isByDistance && plan.goals.run > 0 ? "עם ריצות של \(plan.runKilometers) ק״מ" : "כשמשלימים את היעדים"
        let isAll = plan.period == .month || plan.weeklyTotal == plan.weeklyBudget
        let sum = shekels(plan.weeklyTotal) + (isAll ? "" : " מתוך \(shekels(plan.weeklyBudget))")
        return "\(start) מרוויחים \(sum) בשבוע. אימון נוסף מזכה פי 1.5, מעבר לתקציב."
    }

    var body: some View {
        Section {
            Picker("תקציב", selection: Binding { plan.period } set: { plan.setPeriod($0) }) {
                Text("שבועי").tag(BudgetPlan.Period.week)
                Text("חודשי").tag(BudgetPlan.Period.month)
            }
            .pickerStyle(.segmented)
            Stepper(value: Binding { plan.amount } set: { plan.setAmount($0) }, in: plan.period.allowed, step: plan.period.step) {
                Text(shekels(plan.amount))
                    .font(.system(size: amountSize, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            }
        } header: {
            Text("תקציב")
        } footer: {
            if plan.period == .month {
                Text("יוצא בערך \(shekels((plan.weeklyBudget + 50) / 100 * 100)) לשבוע.")
            }
        }
        Section("יעד שבועי") {
            GoalRows(goals: Binding { plan.goals } set: { plan.setGoals($0) })
        }
        Section("הסכום לריצה") {
            Picker("איך מחשבים את הסכום לריצה", selection: Binding { plan.isByDistance } set: { plan.setByDistance($0) }) {
                Text("סכום קבוע").tag(false)
                Text("לפי מרחק").tag(true)
            }
            .pickerStyle(.segmented)
            if plan.isByDistance {
                Stepper(value: Binding { plan.runKilometers } set: { plan.setRunKilometers($0) }, in: BudgetPlan.allowedRunKilometers) {
                    row("אורך ריצה רגילה") { Text(verbatim: "\(plan.runKilometers) ק״מ").foregroundStyle(.secondary) }
                }
            }
        }
        Section {
            if plan.isShared {
                question
                ForEach(plan.suggestions, id: \.split) { suggestion in
                    choice(isOn: plan.isUsing(suggestion)) { plan = suggestion } label: {
                        Text(suggestion.split.title)
                        BudgetBar(plan: suggestion)
                        BudgetAmounts(plan: suggestion)
                    }
                }
                choice(isOn: plan.hasOwnAmounts) { plan.useOwnAmounts() } label: { Text("סכום אחר") }
            }
            if !hasGoals {
                Text("בוחרים לפחות אימון אחד בשבוע, ואז יופיעו כאן הצעות.")
            } else if plan.hasOwnAmounts || !plan.isShared {
                amounts
            }
        } header: {
            Text(hasGoals && !plan.isShared ? "כמה שווה אימון" : "הצעות לחלוקה")
        } footer: {
            Text(note)
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("מה שווה לך יותר?")
            Picker("מה שווה לך יותר?", selection: Binding { plan.preferred } set: { plan.prefer($0) }) {
                Text("ריצה").tag(WorkoutKind?.some(.run))
                Text("אותו דבר").tag(WorkoutKind?.none)
                Text("כוח").tag(WorkoutKind?.some(.strength))
            }
            .pickerStyle(.segmented)
        }
        .padding(.vertical, 4)
    }

    /// One of the ways to divide the budget, with a mark on the one in use.
    private func choice(isOn: Bool, action: @escaping () -> Void, @ViewBuilder label: () -> some View) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 8) { label() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(isOn ? .primary : .tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    /// The amounts one by one. Changing one changes the other, so the total stays within the budget.
    @ViewBuilder private var amounts: some View {
        if plan.isByDistance {
            row("ריצה של \(plan.runKilometers) ק״מ", plan.run)
        }
        stepper(plan.isByDistance ? "קילומטר" : "ריצה", plan.isByDistance ? plan.kilometer : plan.run, at: plan.run, in: plan.runRange) {
            plan.stepRun(up: $0)
        }
        stepper("אימון כוח", plan.strength, at: plan.strength, in: plan.strengthRange) { plan.stepStrength(up: $0) }
    }

    /// Without a goal for the other kind there is nothing to take the difference, and the amount only shows.
    @ViewBuilder private func stepper(
        _ title: String, _ amount: Agorot, at value: Agorot, in range: ClosedRange<Agorot>, step: @escaping (_ up: Bool) -> Void
    ) -> some View {
        if plan.isShared {
            Stepper(
                label: { row(title, amount) },
                onIncrement: value < range.upperBound ? { step(true) } : nil,
                onDecrement: value > range.lowerBound ? { step(false) } : nil
            )
        } else {
            row(title, amount)
        }
    }

    private func row(_ title: String, _ amount: Agorot) -> some View {
        row(title) { Text(shekels(amount)).fontWeight(.semibold) }
    }

    private func row(_ title: String, @ViewBuilder value: () -> some View) -> some View {
        HStack {
            Text(title)
            Spacer()
            value()
        }
    }
}

private extension BudgetPlan.Split {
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

private extension WorkoutKind {
    var color: Color { self == .run ? .primary : Color(.systemGray) }
}

/// The week's budget as a thin bar, cut into one piece for each workout.
private struct BudgetBar: View {
    private static let gap: CGFloat = 2

    let plan: BudgetPlan

    @ScaledMetric(relativeTo: .footnote) private var height = 10.0

    var body: some View {
        GeometryReader { area in
            let count = plan.goals.run + plan.goals.strength
            let point = max(0, area.size.width - Self.gap * CGFloat(count - 1)) / CGFloat(max(1, plan.weeklyTotal))
            HStack(spacing: Self.gap) {
                ForEach(WorkoutKind.allCases, id: \.self) { kind in
                    ForEach(0..<plan.goals[kind], id: \.self) { _ in
                        kind.color.frame(width: point * CGFloat(kind == .run ? plan.run : plan.strength))
                    }
                }
            }
        }
        .frame(height: height)
        .clipShape(.capsule)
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
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                if let kind {
                    kind.color
                        .frame(width: 9, height: 9)
                        .clipShape(.rect(cornerRadius: 3))
                }
                Text(title)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            Text(shekels(amount))
                .fontWeight(.semibold)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
