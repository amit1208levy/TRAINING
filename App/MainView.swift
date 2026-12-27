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
                        BottomFade().frame(height: 130)
                    }
            }
            // The bar stays behind the keyboard, like a system tab bar.
            .ignoresSafeArea(edges: .bottom)
        }
        .animation(.easeOut(duration: 0.22), value: screen)
        .background(Palette.page.ignoresSafeArea())
        .sheet(isPresented: $isAddingWorkout) {
            UploadView(ledger: ledger)
        }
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

    static let height: CGFloat = 64
    static let margin: CGFloat = 22

    @Binding var screen: Screen
    let addWorkout: () -> Void

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Screen.allCases, id: \.self) { button(for: $0) }
            }
            .padding(5)
            .frame(height: Self.height)
            .background(Palette.bar, in: .capsule)
            .overlay { Capsule().strokeBorder(Palette.ink.opacity(0.08), lineWidth: 1) }
            .shadow(color: .black.opacity(0.6), radius: 16, y: 12)
            .animation(.snappy, value: screen)
            .sensoryFeedback(.selection, trigger: screen)

            AddButton(action: addWorkout)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Self.margin)
    }

    private func button(for item: Screen) -> some View {
        let isOn = item == screen
        return Button {
            screen = item
        } label: {
            VStack(spacing: 2) {
                Image(systemName: item.icon)
                    .font(.system(size: 19, weight: .medium))
                    .frame(height: 24)
                    .accessibilityHidden(true)
                Text(item.title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(isOn ? Palette.gold : Palette.muted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isOn {
                    Capsule()
                        .fill(Palette.tabOn)
                        .matchedGeometryEffect(id: "selected", in: namespace)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(Pressable(scale: 0.94))
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(item.title, systemImage: item.icon) }
    }
}

/// The gold + that opens a new workout, with a ring that keeps growing out of it.
private struct AddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Palette.goldInk)
                .frame(width: BottomBar.height, height: BottomBar.height)
                .background(Palette.goldFill, in: .circle)
                .shadow(color: Palette.gold.opacity(0.35), radius: 14, y: 10)
        }
        .buttonStyle(Pressable(scale: 0.92))
        .accessibilityLabel("אימון חדש")
        .accessibilityShowsLargeContentViewer { Label("אימון חדש", systemImage: "plus") }
        .background { Halo() }
    }
}

private struct Halo: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOut = false

    var body: some View {
        Circle()
            .strokeBorder(Palette.gold, lineWidth: 2)
            .scaleEffect(isOut ? 1.5 : 1)
            .opacity(reduceMotion || isOut ? 0 : 0.5)
            .animateForever(.easeOut(duration: 2.6).repeatForever(autoreverses: false)) { isOut = true }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
