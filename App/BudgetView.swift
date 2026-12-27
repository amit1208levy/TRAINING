import SwiftUI
import TrainingCore

/// The sections of the budget screen: the budget, the week's goals, and what the
/// app suggests each workout is worth. They go inside a form.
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
        Section {
            if hasGoals {
                BudgetBar(plan: plan)
                Picker("איך מחשבים את הסכום לריצה", selection: Binding { plan.isByDistance } set: { plan.setByDistance($0) }) {
                    Text("סכום קבוע").tag(false)
                    Text("לפי מרחק").tag(true)
                }
                .pickerStyle(.segmented)
                amounts
            } else {
                Text("בוחרים לפחות אימון אחד בשבוע, ואז תופיע כאן הצעה.")
            }
        } header: {
            HStack {
                Text(plan.isSuggestion ? "הצעה לחלוקה" : "החלוקה שלך")
                Spacer()
                if !plan.isSuggestion {
                    Button("חזרה להצעה") { plan.useSuggestion() }
                        .font(.footnote.weight(.semibold))
                }
            }
        } footer: {
            Text(note)
        }
    }

    /// Changing one amount changes the other, so the total stays within the budget.
    @ViewBuilder private var amounts: some View {
        let run = Binding { plan.run } set: { plan.setRun($0) }
        if plan.isByDistance {
            let length = plan.runKilometers
            Stepper(value: Binding { length } set: { plan.setRunKilometers($0) }, in: BudgetPlan.allowedRunKilometers) {
                row("אורך ריצה רגילה") { Text(verbatim: "\(length) ק״מ").foregroundStyle(.secondary) }
            }
            row("ריצה של \(length) ק״מ", plan.run)
            // Half a shekel for a kilometer at a time.
            Stepper(value: run, in: plan.runRange, step: 50 * length) { row("קילומטר", plan.kilometer) }
                .disabled(!plan.canAdjust)
        } else {
            Stepper(value: run, in: plan.runRange, step: 500) { row("ריצה", plan.run) }
                .disabled(!plan.canAdjust)
        }
        Stepper(value: Binding { plan.strength } set: { plan.setStrength($0) }, in: plan.strengthRange, step: 500) {
            row("אימון כוח", plan.strength)
        }
        .disabled(!plan.canAdjust)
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

/// The week's budget, cut into one piece for each workout.
private struct BudgetBar: View {
    private static let gap: CGFloat = 2

    let plan: BudgetPlan

    @ScaledMetric(relativeTo: .callout) private var height = 44.0

    private var kinds: [WorkoutKind] { WorkoutKind.allCases.filter { plan.goals[$0] > 0 } }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { area in
                let count = plan.goals.run + plan.goals.strength
                let point = max(0, area.size.width - Self.gap * CGFloat(count - 1)) / CGFloat(max(1, plan.weeklyTotal))
                HStack(spacing: Self.gap) {
                    ForEach(kinds, id: \.self) { kind in
                        ForEach(0..<plan.goals[kind], id: \.self) { _ in
                            piece(kind).frame(width: point * CGFloat(amount(kind)))
                        }
                    }
                }
            }
            .frame(height: height)
            .clipShape(.rect(cornerRadius: 12))
            HStack(spacing: 16) {
                ForEach(kinds, id: \.self) { kind in
                    HStack(spacing: 6) {
                        color(kind)
                            .frame(width: 10, height: 10)
                            .clipShape(.rect(cornerRadius: 3))
                        Text(kind.title)
                    }
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .animation(.snappy, value: plan)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("התקציב השבועי מתחלק: " + kinds.map { "\($0.title) \(plan.goals.text(for: $0)), \(shekels(amount($0)))" }.joined(separator: ". "))
    }

    /// The amount is left out of a piece that is too narrow for it.
    private func piece(_ kind: WorkoutKind) -> some View {
        color(kind)
            .overlay {
                ViewThatFits(in: .horizontal) {
                    Text(shekels(amount(kind)))
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(Color(.systemBackground))
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                    Color.clear
                }
            }
    }

    private func amount(_ kind: WorkoutKind) -> Agorot { kind == .run ? plan.run : plan.strength }

    private func color(_ kind: WorkoutKind) -> Color { kind == .run ? .primary : .primary.opacity(0.6) }
}
