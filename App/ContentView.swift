import SwiftUI
import TrainingCore

/// Placeholder for the week screen, so adding a workout can be tried on a phone.
struct ContentView: View {
    /// Example goals and amounts, kept only while the app is open. The settings
    /// screen and storage on the device will replace them.
    @State private var ledger = Ledger(goals: Goals(run: 2, strength: 1), pay: PayRules(run: .perKilometer(500), strength: 4000))
    @State private var isAddingWorkout = false

    private var versionText: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "גרסת ניסיון \(version) (\(build))"
    }

    var body: some View {
        VStack(spacing: 8) {
            Spacer()
            Text("יתרה")
                .foregroundStyle(.secondary)
            Text(shekels(ledger.summary(now: .now).balance))
                .font(.system(.largeTitle, weight: .bold))
            Button("אימון חדש", systemImage: "plus") { isAddingWorkout = true }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, 16)
            Spacer()
            VStack(spacing: 8) {
                Text("לניסיון: יעד של שתי ריצות ואימון כוח אחד, 5 ₪ לק״מ ו-40 ₪ לאימון כוח. מה שנוסף נמחק כשסוגרים את האפליקציה.")
                Text(versionText)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
        }
        .padding()
        .tint(.primary)
        .sheet(isPresented: $isAddingWorkout) {
            UploadView(ledger: $ledger)
                .tint(.primary)
        }
    }
}

#Preview {
    ContentView()
}
