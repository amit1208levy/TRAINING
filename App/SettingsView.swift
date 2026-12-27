import SwiftUI
import TrainingCore

struct SettingsView: View {
    let ledger: Ledger

    @Environment(Store.self) private var store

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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TitledSection("תקציב ויעדים") {
                        budget
                        if ledger.changesNextWeek(now: store.now) { Note(waitingNote) }
                    }
                    .rise()
                    TitledSection("כשמוציאים יותר מהיתרה") { PolicyChoice(policy: policy) }
                        .rise(0.05)
                    VStack(alignment: .leading, spacing: 10) {
                        applePay
                        Text(version)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)
                    }
                    .rise(0.1)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .bottomBarInset()
            .background(Palette.page)
            .navigationTitle("הגדרות")
        }
    }

    /// The chosen budget with what it asks for and pays, opening the screen that changes it.
    private var budget: some View {
        let plan = ledger.plan
        let pay = ledger.pay(at: ledger.weeks.nextWeekStart(after: store.now))
        return NavigationLink {
            BudgetView()
        } label: {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        BigAmount(amount: plan.amount, size: 36)
                        Text(plan.period == .week ? "לשבוע" : "לחודש")
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.forward")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Palette.muted)
                        .accessibilityHidden(true)
                }
                .padding(.bottom, 8)
                ForEach(WorkoutKind.allCases, id: \.self) { kind in
                    RowDivider()
                    HStack(spacing: 10) {
                        KindIcon(kind: kind)
                        Text(kind.title)
                            .font(.callout.weight(.medium))
                            .foregroundStyle(Palette.ink)
                        Text(plan.goals.text(for: kind))
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                        Spacer(minLength: 4)
                        Text(pay.text(for: kind))
                            .font(.subheadline.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(Palette.gold)
                    }
                    .frame(minHeight: 48)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 4)
            .hero()
            .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
    }

    private var applePay: some View {
        let isConnected = !ledger.expenses.isEmpty
        return NavigationLink {
            ApplePayGuide(lastPayment: ledger.expenses.map(\.paidAt).max().map {
                "\(ledger.weeks.fullDay($0)) בשעה \(ledger.weeks.time($0))"
            })
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "creditcard")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Palette.sage)
                    .frame(width: 36, height: 36)
                    .background(Palette.sage.opacity(0.16), in: .rect(cornerRadius: 12))
                    .accessibilityHidden(true)
                Text("חיבור ל-Apple Pay")
                    .font(.callout)
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 8)
                if isConnected {
                    HStack(spacing: 6) {
                        PulseDot()
                        Text("מחובר")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Palette.sage)
                } else {
                    Text("לא מחובר")
                        .font(.subheadline)
                        .foregroundStyle(Palette.muted)
                }
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Palette.muted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 60)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
    }
}

/// What happens when more is spent than the balance: one of three.
private struct PolicyChoice: View {
    @Binding var policy: OverspendPolicy

    var body: some View {
        VStack(spacing: 0) {
            ForEach(OverspendPolicy.allCases, id: \.self) { option in
                if option != OverspendPolicy.allCases.first { RowDivider() }
                ChoiceRow(title: option.title, isOn: option == policy) { policy = option }
            }
        }
        .card()
        .clipShape(.rect(cornerRadius: 22))
    }
}
