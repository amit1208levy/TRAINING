import SwiftUI
import TrainingCore

struct SettingsView: View {
    let ledger: Ledger

    @Environment(Store.self) private var store

    private var goals: Binding<Goals> {
        Binding { ledger.chosenGoals } set: { goals in store.change { $0.setGoals(goals, now: .now) } }
    }

    private var pay: Binding<PayRules> {
        Binding { ledger.pay } set: { pay in store.change { $0.setPay(pay) } }
    }

    private var policy: Binding<OverspendPolicy> {
        Binding { ledger.policy(at: store.now) } set: { policy in store.change { $0.setPolicy(policy, now: .now) } }
    }

    private var goalsNote: String {
        let current = ledger.goals(at: store.now)
        let start = ledger.weeks.weekday(ledger.weeks.nextWeekStart(after: store.now))
        guard current != ledger.chosenGoals else { return "שינוי ביעד ייכנס לתוקף ב\(start)." }
        let goals = WorkoutKind.allCases.map { "\($0.title) \(current.text(for: $0))" }.joined(separator: ", ")
        return "היעד החדש ייכנס לתוקף ב\(start). השבוע היעד נשאר: \(goals)."
    }

    private var version: String {
        let info = Bundle.main.infoDictionary
        return "גרסה \(info?["CFBundleShortVersionString"] as? String ?? "") (\(info?["CFBundleVersion"] as? String ?? ""))"
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    GoalRows(goals: goals)
                } header: {
                    Text("יעד שבועי")
                } footer: {
                    Text(goalsNote)
                }
                Section {
                    PayRows(pay: pay)
                } header: {
                    Text("כמה שווה אימון")
                } footer: {
                    Text("סכום חדש חל על אימונים שיתווספו מעכשיו.")
                }
                Section("כשמוציאים יותר מהיתרה") {
                    Picker("כשמוציאים יותר מהיתרה", selection: policy) {
                        ForEach(OverspendPolicy.allCases, id: \.self) { Text($0.title) }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                }
                Section {
                    NavigationLink("חיבור ל-Apple Pay") {
                        ApplePayGuide(lastPayment: ledger.expenses.map(\.paidAt).max().map {
                            "\(ledger.weeks.fullDay($0)) בשעה \(ledger.weeks.time($0))"
                        })
                    }
                } footer: {
                    Text(version)
                }
            }
            .bottomBarInset()
            .navigationTitle("הגדרות")
        }
    }
}

struct GoalRows: View {
    @Binding var goals: Goals

    var body: some View {
        stepper(.run, value: Binding { goals.run } set: { goals = Goals(run: $0, strength: goals.strength) })
        stepper(.strength, value: Binding { goals.strength } set: { goals = Goals(run: goals.run, strength: $0) })
    }

    private func stepper(_ kind: WorkoutKind, value: Binding<Int>) -> some View {
        Stepper(value: value, in: Goals.allowed) {
            ValueRow(title: kind.title, value: goals.text(for: kind))
        }
    }
}

struct PayRows: View {
    @Binding var pay: PayRules

    /// The amounts of both ways to pay for a run, so switching between them forgets nothing.
    @State private var fixed: Agorot = 4000
    @State private var perKilometer: Agorot = 500

    private var isByDistance: Bool {
        if case .perKilometer = pay.run { true } else { false }
    }

    private var runAmount: Agorot {
        switch pay.run {
        case .fixed(let amount), .perKilometer(let amount): amount
        }
    }

    var body: some View {
        Picker("איך מחשבים את הסכום לריצה", selection: Binding { isByDistance } set: { setRun(byDistance: $0, amount: $0 ? perKilometer : fixed) }) {
            Text("סכום קבוע").tag(false)
            Text("לפי מרחק").tag(true)
        }
        .pickerStyle(.segmented)
        .onAppear { remember(runAmount, byDistance: isByDistance) }

        stepper(
            "ריצה", isByDistance ? "\(shekels(runAmount)) לק״מ" : shekels(runAmount), step: isByDistance ? 100 : 500,
            value: Binding { runAmount } set: { setRun(byDistance: isByDistance, amount: $0) }
        )
        stepper("כוח", shekels(pay.strength), step: 500, value: Binding { pay.strength } set: { pay = PayRules(run: pay.run, strength: $0) })
    }

    private func stepper(_ title: String, _ text: String, step: Agorot, value: Binding<Agorot>) -> some View {
        Stepper(value: value, in: step...50_000, step: step) {
            ValueRow(title: title, value: text)
        }
    }

    private func setRun(byDistance: Bool, amount: Agorot) {
        remember(amount, byDistance: byDistance)
        pay = PayRules(run: byDistance ? .perKilometer(amount) : .fixed(amount), strength: pay.strength)
    }

    private func remember(_ amount: Agorot, byDistance: Bool) {
        if byDistance { perKilometer = amount } else { fixed = amount }
    }
}

private struct ValueRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).foregroundStyle(.secondary)
        }
    }
}
