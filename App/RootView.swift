import SwiftUI

struct RootView: View {
    @State private var store = Store.shared
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch store.status {
            case .firstUse: SetupView()
            case .ready(let ledger): MainView(ledger: ledger)
            case .unreadable: UnreadableView()
            }
        }
        .environment(store)
        .alert("השינוי לא נשמר", isPresented: $store.saveFailed) {
            Button("אישור") {}
        } message: {
            Text("כדאי לבדוק שיש מקום פנוי באייפון ולנסות שוב.")
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { store.refresh() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            store.refresh()
        }
    }
}

private struct UnreadableView: View {
    @Environment(Store.self) private var store
    @State private var isConfirming = false

    var body: some View {
        ContentUnavailableView {
            Label("הנתונים לא נפתחו", systemImage: "exclamationmark.triangle")
        } description: {
            Text("הם עדיין שמורים באייפון. כדאי לנסות שוב.")
        } actions: {
            Button("ניסיון נוסף") { store.load() }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .fontWeight(.semibold)
            Button("התחלה מחדש", role: .destructive) { isConfirming = true }
        }
        .confirmationDialog("להתחיל מחדש?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("התחלה מחדש", role: .destructive) { store.startOver() }
        } message: {
            Text("היתרה, האימונים וההוצאות לא יופיעו יותר באפליקציה.")
        }
    }
}
