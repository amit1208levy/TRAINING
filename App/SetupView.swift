import SwiftUI
import TrainingCore

/// Shown once: the budget and the goals to start with.
struct SetupView: View {
    @Environment(Store.self) private var store
    @State private var plan = BudgetPlan()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Coin()
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 18)
                Text("קובעים תקציב")
                    .font(.serif(34, relativeTo: .largeTitle))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .rise(0.1)
                    .padding(.bottom, 8)
                Text("את התקציב מרוויחים באימונים: כל אימון מוסיף ליתרה, וכל תשלום ב-Apple Pay מוריד ממנה. אחרי ששני היעדים הושלמו, אימון נוסף מזכה \(Text("פי 1.5").fontWeight(.semibold).foregroundStyle(Palette.gold)).")
                    .font(.subheadline)
                    .foregroundStyle(Palette.muted)
                    .fixedSize(horizontal: false, vertical: true)
                    .rise(0.16)
                    .padding(.bottom, 20)
                BudgetSections(plan: $plan, delay: 0.22)
                    .padding(.bottom, 10)
                Note("את הכול אפשר לשנות אחר כך בהגדרות.")
                    .rise(0.4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 24)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) { clockCover }
        .background(Palette.page)
        .bottomButton {
            MainButton("התחלה", icon: "chevron.forward") { store.start(plan: plan) }
                .rise(0.36)
        }
    }

    /// The page behind the clock, so what scrolls up fades out before it gets there.
    private var clockCover: some View {
        Color.clear
            .frame(height: 0)
            .background {
                LinearGradient(
                    stops: [.init(color: Palette.page, location: 0.75), .init(color: Palette.page.opacity(0), location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
                .padding(.bottom, -20)
                .ignoresSafeArea(edges: .top)
            }
            .allowsHitTesting(false)
    }
}

/// The gold coin at the top of the first screen, with a ring of ticks that
/// turns slowly and a spark going round it.
private struct Coin: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIn = false
    @State private var isTurning = false
    @State private var isOrbiting = false

    var body: some View {
        ZStack {
            Circle()
                .stroke(Palette.gold.opacity(0.28), lineWidth: 1)
                .frame(width: 108, height: 108)
            Circle()
                .stroke(Palette.gold.opacity(0.55), style: StrokeStyle(lineWidth: 5, dash: [1, 3.92]))
                .frame(width: 94, height: 94)
                .rotationEffect(.degrees(isTurning ? 360 : 0))
            Circle()
                .fill(Palette.coin)
                .frame(width: 72, height: 72)
                .shadow(color: Palette.gold.opacity(0.3), radius: 14, y: 6)
            Circle()
                .stroke(Palette.goldInk.opacity(0.28), lineWidth: 1)
                .frame(width: 62, height: 62)
            Text(verbatim: "₪")
                .font(.custom(Serif.medium.name, fixedSize: 30))
                .foregroundStyle(Palette.goldInk)
            Circle()
                .fill(Palette.goldLight)
                .frame(width: 6, height: 6)
                .offset(y: -54)
                .rotationEffect(.degrees(isOrbiting ? 360 : 0))
        }
        .frame(width: 112, height: 112)
        .scaleEffect(isIn || reduceMotion ? 1 : 0.55)
        .rotationEffect(.degrees(isIn || reduceMotion ? 0 : -40))
        .opacity(isIn || reduceMotion ? 1 : 0)
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.8)) { isIn = true }
        }
        .animateForever(.linear(duration: 48).repeatForever(autoreverses: false)) { isTurning = true }
        .animateForever(.linear(duration: 7).repeatForever(autoreverses: false)) { isOrbiting = true }
        .accessibilityHidden(true)
    }
}
