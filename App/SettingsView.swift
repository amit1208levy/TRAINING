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
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    TitledSection("יעד שבועי") {
                        GoalRows(goals: goals)
                        Note(goalsNote)
                    }
                    .rise()
                    TitledSection("כמה שווה אימון") {
                        PayRows(pay: pay)
                        Note("סכום חדש חל על אימונים שיתווספו מעכשיו.")
                    }
                    .rise(0.05)
                    TitledSection("כשמוציאים יותר מהיתרה") { PolicyChoice(policy: policy) }
                        .rise(0.1)
                    VStack(alignment: .leading, spacing: 10) {
                        applePay
                        Text(version)
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)
                    }
                    .rise(0.15)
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

/// How many workouts of each kind to do in a week.
struct GoalRows: View {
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

/// What a workout is worth.
struct PayRows: View {
    @Binding var pay: PayRules

    /// The amounts of both ways to pay for a run, so switching between them forgets nothing.
    @State private var fixed: Agorot = 4000
    @State private var perKilometer: Agorot = 500

    private static let most: Agorot = 50_000

    private var isByDistance: Bool {
        if case .perKilometer = pay.run { true } else { false }
    }

    private var runAmount: Agorot {
        switch pay.run {
        case .fixed(let amount), .perKilometer(let amount): amount
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            RunPayPicker(isByDistance: Binding { isByDistance } set: { setRun(byDistance: $0, amount: $0 ? perKilometer : fixed) })
                .padding(.leading, 4)
                .padding(.bottom, 2)
            row(
                "ריצה", isByDistance ? "\(shekels(runAmount)) לק״מ" : shekels(runAmount),
                labels: ("פחות כסף לריצה", "יותר כסף לריצה"), step: isByDistance ? 100 : 500, amount: runAmount
            ) { setRun(byDistance: isByDistance, amount: $0) }
            RowDivider(inset: 6)
            row(
                "כוח", shekels(pay.strength),
                labels: ("פחות כסף לאימון כוח", "יותר כסף לאימון כוח"), step: 500, amount: pay.strength
            ) { pay = PayRules(run: pay.run, strength: $0) }
        }
        .padding(.top, 10)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .card(Palette.payCard, edge: Palette.gold.opacity(0.12))
        .onAppear { remember(runAmount, byDistance: isByDistance) }
    }

    /// Steps of `step`, from one step up to ₪500.
    private func row(
        _ title: String, _ text: String, labels: (less: String, more: String), step: Agorot, amount: Agorot,
        set: @escaping (Agorot) -> Void
    ) -> some View {
        StepperRow(
            title: title, value: text, isMoney: true, fill: Palette.payRaised,
            less: .init(label: labels.less, isPossible: amount > step) { set(max(step, amount - step)) },
            more: .init(label: labels.more, isPossible: amount < Self.most) { set(min(Self.most, amount + step)) }
        )
        .padding(.leading, 6)
    }

    private func setRun(byDistance: Bool, amount: Agorot) {
        remember(amount, byDistance: byDistance)
        pay = PayRules(run: byDistance ? .perKilometer(amount) : .fixed(amount), strength: pay.strength)
    }

    private func remember(_ amount: Agorot, byDistance: Bool) {
        if byDistance { perKilometer = amount } else { fixed = amount }
    }
}

/// What happens when more is spent than the balance: one of three.
private struct PolicyChoice: View {
    @Binding var policy: OverspendPolicy

    var body: some View {
        VStack(spacing: 0) {
            ForEach(OverspendPolicy.allCases, id: \.self) { option in
                if option != OverspendPolicy.allCases.first { RowDivider() }
                row(option)
            }
        }
        .card()
        .clipShape(.rect(cornerRadius: 22))
        .sensoryFeedback(.selection, trigger: policy)
    }

    private func row(_ option: OverspendPolicy) -> some View {
        let isOn = option == policy
        return Button {
            withAnimation(.snappy) { policy = option }
        } label: {
            HStack(spacing: 12) {
                Text(option.title)
                    .font(.callout.weight(isOn ? .semibold : .regular))
                    .foregroundStyle(Palette.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ZStack {
                    if isOn {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(Palette.goldInk)
                            .frame(width: 26, height: 26)
                            .background(Palette.goldFill, in: .circle)
                            .transition(.scale.combined(with: .opacity))
                    } else {
                        Circle()
                            .strokeBorder(Palette.ink.opacity(0.24), lineWidth: 1.5)
                            .frame(width: 26, height: 26)
                    }
                }
                .accessibilityHidden(true)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 54)
            .background(isOn ? Palette.gold.opacity(0.1) : Color.clear)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
