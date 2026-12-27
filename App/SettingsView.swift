import SwiftUI
import TrainingCore

struct SettingsView: View {
    let ledger: Ledger

    @Environment(Store.self) private var store

    private var isConnected: Bool { !ledger.expenses.isEmpty }

    private var policy: Binding<OverspendPolicy> {
        Binding { ledger.policy(at: store.now) } set: { policy in store.change { $0.setPolicy(policy, now: .now) } }
    }

    /// When a changed budget starts, and what this week still goes by.
    private var waitingNote: String {
        let goals = ledger.goals(at: store.now), pay = ledger.pay(at: store.now)
        let start = ledger.weeks.fullDay(ledger.weeks.nextWeekStart(after: store.now))
        let current = WorkoutKind.allCases.map { "\($0.title) \(goals.text(for: $0)), \(pay.text(for: $0))" }.joined(separator: ". ")
        return "השינוי ייכנס לתוקף ב\(start). עד אז: \(current)."
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "גרסה \(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    var body: some View {
        let plan = ledger.plan
        NavigationStack {
            Page(picture: .light) { _ in
                VStack(alignment: .leading, spacing: 24) {
                    ScreenHeader(
                        state: StatePill(isApplePayConnected: isConnected), side: version,
                        title: plan.period == .week ? "התקציב שלך לשבוע" : "התקציב שלך לחודש", amount: plan.amount
                    )
                    VStack(alignment: .leading, spacing: 8) {
                        budget(plan)
                        if ledger.changesNextWeek(now: store.now) { Note(waitingNote) }
                    }
                    .rise(0.2)
                }
                TitledSection("כשמוציאים יותר מהיתרה") { PolicyChoice(policy: policy) }
                    .rise(0.28)
                applePay
                    .rise(0.36)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    /// What the budget asks for and pays, opening the screen that changes it.
    private func budget(_ plan: BudgetPlan) -> some View {
        let pay = ledger.pay(at: ledger.weeks.nextWeekStart(after: store.now))
        return NavigationLink {
            BudgetView()
        } label: {
            VStack(spacing: 0) {
                ForEach(WorkoutKind.allCases, id: \.self) { kind in
                    HStack(spacing: 16) {
                        KindIcon(kind: kind)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(kind.title)
                                .font(.callout.weight(.medium))
                                .foregroundStyle(Palette.ink)
                            Text(plan.goals[kind] == 0 ? "בלי יעד" : "\(plan.goals.text(for: kind)) בשבוע")
                                .font(.footnote)
                                .foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                        Text(pay.text(for: kind))
                            .font(.callout.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.goldLight)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .frame(minHeight: 64)
                    RowDivider()
                }
                HStack(spacing: 16) {
                    Text("שינוי התקציב והיעדים")
                        .foregroundStyle(Palette.goldLight)
                    Spacer(minLength: 0)
                    Forward()
                }
                .font(.callout.weight(.semibold))
                .padding(.horizontal, 16)
                .frame(minHeight: 56)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 8)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
    }

    private var applePay: some View {
        NavigationLink {
            ApplePayGuide(lastPayment: ledger.expenses.map(\.paidAt).max().map {
                "\(ledger.weeks.fullDay($0)) בשעה \(ledger.weeks.time($0))"
            })
        } label: {
            HStack(spacing: 16) {
                Text("חיבור ל-Apple Pay")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
                Text(isConnected ? "מחובר" : "לא מחובר")
                    .font(.footnote)
                    .foregroundStyle(isConnected ? Palette.sage : Palette.muted)
                Forward()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .frame(minHeight: 64)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}

/// The small arrow of a row that opens another screen.
private struct Forward: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.muted)
            .accessibilityHidden(true)
    }
}

/// What happens when more is spent than the balance: one of three.
private struct PolicyChoice: View {
    @Binding var policy: OverspendPolicy

    var body: some View {
        VStack(spacing: 0) {
            ForEach(OverspendPolicy.allCases, id: \.self) { option in
                ChoiceRow(title: option.title, isOn: option == policy) { policy = option }
            }
        }
        .padding(8)
        .card()
    }
}
