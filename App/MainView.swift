import SwiftUI
import TrainingCore

/// The three screens, with the bar that switches between them. The settings
/// open from the ⋯ at the top of each.
struct MainView: View {
    let ledger: Ledger

    @Environment(Store.self) private var store
    @State private var screen = BottomBar.Screen.week
    @State private var isAddingWorkout = false
    @State private var isShowingSettings = false

    /// Whether payments arrive from Apple Pay. Payments typed in by hand don't tell.
    private var isConnected: Bool { ledger.expenses.contains { !$0.isManual } }

    var body: some View {
        let summary = ledger.summary(now: store.now)
        ZStack {
            Group {
                switch screen {
                case .week:
                    WeekView(ledger: ledger, summary: summary, history: ledger.history(now: store.now), weeks: ledger.weeks, now: store.now)
                case .expenses:
                    ExpensesView(summary: summary, weeks: ledger.weeks, now: store.now, isConnected: isConnected)
                case .friends:
                    FriendsView(ledger: ledger, now: store.now)
                }
            }
            .transition(.opacity)
            .environment(\.cornerButton, CornerButton(icon: "ellipsis", label: "הגדרות") { isShowingSettings = true })

            VStack(spacing: 0) {
                Spacer()
                BottomBar(screen: $screen) { isAddingWorkout = true }
                    .background(alignment: .bottom) {
                        BottomFade().frame(height: 128)
                    }
            }
            // The bar stays behind the keyboard, like a system tab bar.
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(.easeOut(duration: 0.3), value: screen)
        .background { SoftLight() }
        .sheet(isPresented: $isAddingWorkout) {
            // The balance rolls to its new amount while the window closes.
            UploadView(ledger: ledger) { screen = .week }
        }
        .sheet(isPresented: $isShowingSettings) {
            SettingsView(ledger: ledger, isConnected: isConnected)
        }
        .sensoryFeedback(.success, trigger: ledger.entries.count)
        .task { await Notifier.askPermission() }
        // After every change, and when a new week starts, the evening notifications are scheduled again.
        .task(id: AlertsKey(ledger: ledger, week: ledger.weeks.weekStart(of: store.now))) {
            await Notifier.schedule(for: ledger)
        }
        // What the group sees follows every change, and a new week.
        .task(id: AlertsKey(ledger: ledger, week: ledger.weeks.weekStart(of: store.now))) {
            await Friends.shared.sync(ledger, now: .now)
        }
        // A link to a group was opened.
        .onChange(of: Friends.shared.invitesOpened) { screen = .friends }
        .onAppear { if Friends.shared.pendingInvite != nil { screen = .friends } }
    }
}

private struct AlertsKey: Equatable {
    let ledger: Ledger
    let week: Date
}

struct BottomBar: View {
    enum Screen: CaseIterable {
        case week, expenses, friends

        var title: LocalizedStringKey {
            switch self {
            case .week: "השבוע"
            case .expenses: "הוצאות"
            case .friends: "חברים"
            }
        }

        var icon: String {
            switch self {
            case .week: "house"
            case .expenses: "creditcard"
            case .friends: "person.2"
            }
        }
    }

    private static let height: CGFloat = 64
    /// What the bar covers at the bottom of the screen, with the space below it.
    static let space = height + Metrics.margin

    @Binding var screen: Screen
    let addWorkout: () -> Void

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 0) {
                ForEach(Screen.allCases, id: \.self) { button(for: $0) }
            }
            .padding(4)
            .frame(height: Self.height)
            .modifier(BarGlass())
            .animation(.snappy, value: screen)
            .sensoryFeedback(.selection, trigger: screen)

            addButton
        }
        .padding(.horizontal, Metrics.margin)
        .padding(.bottom, Metrics.margin)
    }

    private func button(for item: Screen) -> some View {
        let isOn = item == screen
        return Button {
            screen = item
        } label: {
            VStack(spacing: 2) {
                Image(systemName: item.icon)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 24)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.system(size: 13, weight: .medium))
            }
            .foregroundStyle(isOn ? Palette.goldLight : Palette.ink.opacity(0.78))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isOn {
                    Capsule()
                        .fill(Palette.chosen)
                        .matchedGeometryEffect(id: "selected", in: namespace)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressable(scale: 0.94))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(item.title, systemImage: item.icon) }
    }

    /// The gold + that opens a new workout.
    private var addButton: some View {
        Button(action: addWorkout) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Palette.goldInk)
                .frame(width: Self.height, height: Self.height)
                .background {
                    Circle()
                        .fill(Palette.goldFill)
                        .shadow(color: Palette.gold.opacity(0.4), radius: 16, y: 8)
                }
        }
        .buttonStyle(Pressable(scale: 0.92))
        .accessibilityLabel("אימון חדש")
        .accessibilityShowsLargeContentViewer { Label("אימון חדש", systemImage: "plus") }
    }
}

/// The glass of the bar. From iOS 26 it is the system's own, which bends what
/// scrolls behind it.
private struct BarGlass: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular.tint(Palette.page.opacity(0.5)), in: .capsule)
        } else {
            content
                .glass(in: .capsule)
                .environment(\.isOverRoad, true)
        }
    }
}
