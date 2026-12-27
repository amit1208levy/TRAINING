import SwiftUI
import TrainingCore

/// Shown once: the goals and amounts to start with.
struct SetupView: View {
    @Environment(Store.self) private var store
    @State private var goals = Goals(run: 2, strength: 1)
    @State private var pay = PayRules(run: .perKilometer(500), strength: 4000)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("כל אימון מוסיף כסף לתקציב שלך, וכל תשלום ב-Apple Pay מוריד ממנו. אחרי ששני היעדים הושלמו, אימון נוסף מזכה פי 1.5.")
                }
                Section("יעד שבועי") { GoalRows(goals: $goals) }
                Section {
                    PayRows(pay: $pay)
                } header: {
                    Text("כמה שווה אימון")
                } footer: {
                    Text("את הכול אפשר לשנות אחר כך בהגדרות.")
                }
            }
            .navigationTitle("קובעים יעדים")
            .safeAreaInset(edge: .bottom) {
                MainButton("התחלה") { store.start(goals: goals, pay: pay) }
            }
        }
    }
}
