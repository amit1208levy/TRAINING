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
            switch screen {
            case .week: WeekView(summary: summary, weeks: ledger.weeks)
            case .expenses: ExpensesView(summary: summary, weeks: ledger.weeks, isConnected: !ledger.expenses.isEmpty)
            case .settings: SettingsView(ledger: ledger)
            }
            VStack {
                Spacer()
                BottomBar(screen: $screen) { isAddingWorkout = true }
            }
            // The bar stays behind the keyboard, like a system tab bar.
            .ignoresSafeArea(edges: .bottom)
        }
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

    static let height: CGFloat = 62
    static let margin: CGFloat = 24

    @Binding var screen: Screen
    let addWorkout: () -> Void

    @Namespace private var namespace

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Screen.allCases, id: \.self) { button(for: $0) }
            }
            .padding(4)
            .frame(height: Self.height)
            .modifier(BarSurface())
            .animation(.snappy, value: screen)

            Button(action: addWorkout) {
                Image(systemName: "plus")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Color(.systemBackground))
                    .frame(width: Self.height, height: Self.height)
                    .background(Color.primary, in: .circle)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("אימון חדש")
            .accessibilityShowsLargeContentViewer { Label("אימון חדש", systemImage: "plus") }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, Self.margin)
    }

    private func button(for item: Screen) -> some View {
        Button {
            screen = item
        } label: {
            VStack(spacing: 1) {
                Image(systemName: item.icon)
                    .font(.system(size: 20, weight: .medium))
                    .frame(height: 26)
                Text(item.title)
                    .font(.system(size: 11, weight: .semibold))
            }
            .opacity(item == screen ? 1 : 0.6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if item == screen {
                    Capsule()
                        .fill(Color.primary.opacity(0.1))
                        .matchedGeometryEffect(id: "selected", in: namespace)
                }
            }
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(item == screen ? .isSelected : [])
        .accessibilityShowsLargeContentViewer { Label(item.title, systemImage: item.icon) }
    }
}

/// Glass where the system has it, and the material that came before it elsewhere.
private struct BarSurface: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content
                .background(.regularMaterial, in: .capsule)
                .shadow(color: .black.opacity(0.12), radius: 15, y: 8)
        }
    }
}
