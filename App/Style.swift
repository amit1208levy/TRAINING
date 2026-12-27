import SwiftUI

extension View {
    /// A card on the gray background, as in Apple's own apps.
    func card() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }

    /// Leaves room for the bar at the bottom, so it never hides the end of a screen.
    func bottomBarInset() -> some View {
        safeAreaInset(edge: .bottom) {
            Color.clear.frame(height: BottomBar.height + BottomBar.margin)
        }
    }
}

/// A title with its cards below it.
struct TitledSection<Content: View>: View {
    private let title: LocalizedStringKey
    private let content: Content

    init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.bold())
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            content
        }
    }
}

/// The main button at the bottom of a screen: black with white text, and the
/// other way round in dark mode.
struct MainButton: View {
    private let title: LocalizedStringKey
    private let action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .fontWeight(.semibold)
                .foregroundStyle(Color(.systemBackground))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .padding()
        .background(.bar)
    }
}
