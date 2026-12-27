import SwiftUI
import TrainingCore

/// Shown once: the budget and the goals to start with, on the road to the first goal.
struct SetupView: View {
    @Environment(Store.self) private var store
    @State private var plan = BudgetPlan()

    var body: some View {
        Page(picture: .road(sign: "היעד"), bottomSpace: Metrics.margin) { area in
            VStack(alignment: .leading, spacing: 0) {
                welcome
                Spacer(minLength: area.size.width * 0.5)
            }
            // Leaves the runner and the end of the road in sight.
            .frame(minHeight: area.size.width * 1.06)

            BudgetSections(plan: $plan, delay: 0.24)
            Note("את הכול אפשר לשנות אחר כך בהגדרות.")
                .rise(0.4)
        }
        .bottomButton {
            MainButton("התחלה", icon: "chevron.forward") { store.start(plan: plan) }
                .rise(0.36)
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("קובעים תקציב")
                .font(.heading)
                .foregroundStyle(Palette.bright)
                .accessibilityAddTraits(.isHeader)
                .rise(0.08)
            Text("את התקציב מרוויחים באימונים: כל אימון מוסיף ליתרה, וכל תשלום ב-Apple Pay מוריד ממנה. אחרי ששני היעדים הושלמו, אימון נוסף מזכה \(Text("פי 1.5").fontWeight(.semibold).foregroundStyle(Palette.goldLight)).")
                .font(.callout)
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .rise(0.14)
        }
        .onSky()
    }
}
