import SwiftUI
import TrainingCore

/// The three screens, with the bar that switches between them.
struct MainView: View {
    let ledger: Ledger

    @Environment(Store.self) private var store
    @State private var screen = BottomBar.Screen.week
    @State private var isAddingWorkout = false

    var body: some View {
        let summary = ledger.summary(now: store.now)
        ZStack {
            Group {
                switch screen {
                case .week:
                    WeekView(summary: summary, history: ledger.history(now: store.now), weeks: ledger.weeks, now: store.now)
                case .expenses:
                    ExpensesView(summary: summary, weeks: ledger.weeks, now: store.now, isConnected: !ledger.expenses.isEmpty)
                case .settings:
                    SettingsView(ledger: ledger)
                }
            }
            .transition(.opacity)

            VStack(spacing: 0) {
                Spacer()
                BottomBar(screen: $screen) { isAddingWorkout = true }
                    .background(alignment: .bottom) {
                        BottomFade().frame(height: 136)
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
        .sensoryFeedback(.success, trigger: ledger.entries.count)
    }
}

struct BottomBar: View {
    enum Screen: CaseIterable {
        case week, expenses, settings

        var title: LocalizedStringKey {
            switch self {
            case .week: "השבוע"
            case .expenses: "הוצאות"
            case .settings: "הגדרות"
            }
        }

        var icon: String {
            switch self {
            case .week: "house"
            case .expenses: "creditcard"
            case .settings: "slider.horizontal.3"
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
