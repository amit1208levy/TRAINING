import SwiftUI
import TrainingCore

/// Opened from the ⋯ at the top of the main screens, over them.
struct SettingsView: View {
    let ledger: Ledger
    /// Whether payments arrive from Apple Pay.
    let isConnected: Bool

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage(Notifier.key(.overspend)) private var overspendAlert = true
    @AppStorage(Notifier.key(.goalsOutOfReach)) private var outOfReachAlert = true
    @AppStorage(Notifier.key(.reminder)) private var reminderAlert = true
    /// Notifications were turned off for the app in the iPhone's settings.
    @State private var isDenied = false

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
            Page(picture: .light, bottomSpace: 48) { _ in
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
                TitledSection("מעבר ליעד") { bonus }
                    .rise(0.28)
                TitledSection("כשמוציאים יותר מהיתרה") { PolicyChoice(policy: policy) }
                    .rise(0.32)
                TitledSection("התראות") { alerts }
                    .rise(0.36)
                applePay
                    .rise(0.4)
            }
            .environment(\.cornerButton, CornerButton(icon: "xmark", label: "סגירה") { dismiss() })
            .toolbar(.hidden, for: .navigationBar)
        }
        .task { isDenied = await Notifier.isDenied() }
        .onChange(of: [overspendAlert, outOfReachAlert, reminderAlert]) {
            Task { await Notifier.schedule(for: ledger) }
        }
    }

    /// One and a half times for every workout beyond both goals.
    private var bonus: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 16) {
                Text("אחרי ששני היעדים הושלמו, כל אימון נוסף באותו שבוע מזכה פי 1.5.")
                    .font(.callout)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: "×1.5")
                    .font(.heading)
                    .foregroundStyle(Palette.goldLight)
            }
            Text("השבוע: \(ledger.summary(now: store.now).bonusNote)")
                .font(.footnote)
                .foregroundStyle(Palette.muted)
        }
        .padding(24)
        .card()
        .accessibilityElement(children: .combine)
    }

    private var alerts: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(spacing: 0) {
                alert(.overspend, isOn: $overspendAlert)
                RowDivider()
                alert(.goalsOutOfReach, isOn: $outOfReachAlert)
                RowDivider()
                alert(.reminder, isOn: $reminderAlert)
            }
            .padding(.horizontal, 8)
            .card()
            if isDenied {
                Note("ההתראות כבויות בהגדרות של האייפון. כדי לקבל אותן, מפעילים אותן שם.")
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    OutlineLabel("פתיחת ההגדרות של האייפון")
                }
                .buttonStyle(Pressable())
            }
        }
    }

    private func alert(_ kind: AlertKind, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text(kind.title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Text(kind.note)
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(Palette.gold)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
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
