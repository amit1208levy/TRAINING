import SwiftUI
import TrainingCore

/// The balance, the goals and the workouts of this week.
struct WeekView: View {
    let summary: WeekSummary
    let weeks: WeekCalendar

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(weeks.range(from: summary.weekStart, to: summary.lastDay))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                        BalanceCard(summary: summary)
                    }
                    TitledSection("יעדים") { GoalTiles(summary: summary) }
                    TitledSection("אימונים") { workouts }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
            }
            .bottomBarInset()
            .background(Color(.systemGroupedBackground))
            .navigationTitle("השבוע")
        }
    }

    @ViewBuilder private var workouts: some View {
        if summary.workouts.isEmpty {
            Text("עוד אין אימונים השבוע. אחרי אימון לוחצים על + ובוחרים צילום מסך מ-Strava.")
                .foregroundStyle(.secondary)
                .padding(16)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(summary.workouts.reversed()) { item in
                    row(item)
                    if item.id != summary.workouts.first?.id {
                        Divider().padding(.leading, 64)
                    }
                }
            }
            .card()
        }
    }

    private func row(_ item: CountedWorkout) -> some View {
        HStack(spacing: 12) {
            Image(systemName: item.workout.kind.icon)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 36, height: 36)
                .background(Color(.systemGray5), in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.workout.title)
                    .fontWeight(.medium)
                Text(weeks.weekday(item.workout.startedAt) + (item.hasBonus ? ", פי 1.5" : ""))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            Text(shekels(item.amount))
                .fontWeight(.semibold)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }
}

/// Black in light mode and white in dark mode.
private struct BalanceCard: View {
    let summary: WeekSummary

    @ScaledMetric(relativeTo: .largeTitle) private var amountSize = 64.0

    /// How much of the money available this week is still there.
    private var part: CGFloat {
        let available = summary.carriedOver + summary.earned
        return available > 0 ? min(1, max(0, CGFloat(summary.balance) / CGFloat(available))) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(summary.balance < 0 ? "הוצאת יותר מהתקציב" : "נשאר לך להוציא")
                .fontWeight(.medium)
                .opacity(0.7)
            Text(shekels(summary.balance))
                .font(.system(size: amountSize, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .contentTransition(.numericText())
            GeometryReader { area in
                Capsule()
                    .opacity(0.25)
                    .overlay(alignment: .leading) {
                        Capsule().frame(width: area.size.width * part)
                    }
            }
            .frame(height: 6)
            .padding(.top, 14)
            .accessibilityHidden(true)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    fact("משבוע שעבר", summary.carriedOver)
                    Spacer(minLength: 10)
                    fact("הרווחת", summary.earned)
                    Spacer(minLength: 10)
                    fact("הוצאת", summary.spent)
                }
                VStack(alignment: .leading, spacing: 4) {
                    fact("משבוע שעבר", summary.carriedOver)
                    fact("הרווחת", summary.earned)
                    fact("הוצאת", summary.spent)
                }
            }
            .font(.footnote)
            .opacity(0.7)
            .padding(.top, 10)
        }
        .foregroundStyle(Color(.systemBackground))
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary, in: .rect(cornerRadius: 28))
        .accessibilityElement(children: .combine)
        .animation(.snappy, value: summary.balance)
    }

    private func fact(_ title: String, _ amount: Agorot) -> some View {
        Text(verbatim: "\(title) \(shekels(amount))")
            .lineLimit(1)
    }
}

private struct GoalTiles: View {
    let summary: WeekSummary

    @Environment(\.dynamicTypeSize) private var typeSize
    /// The same for both symbols, so everything below them lines up.
    @ScaledMetric(relativeTo: .callout) private var iconHeight = 22.0

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            ForEach(WorkoutKind.allCases, id: \.self) { tile($0) }
        }
        // Both tiles are as tall as the taller one.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ kind: WorkoutKind) -> some View {
        let done = summary.done[kind, default: 0], goal = summary.goals[kind]
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: kind.icon)
                    .frame(height: iconHeight)
                Text(kind.title)
            }
            .font(.callout.weight(.semibold))
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: "\(done)")
                    .font(.title.bold())
                if goal > 0 {
                    Text(verbatim: "מתוך \(goal)")
                        .fontWeight(.semibold)
                        .foregroundStyle(.secondary)
                }
            }
            if goal > 0 {
                HStack(spacing: 4) {
                    ForEach(0..<goal, id: \.self) { index in
                        Capsule()
                            .fill(index < done ? Color.primary : Color(.systemGray5))
                            .frame(height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
            Text(summary.note(for: kind))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
        .accessibilityElement(children: .combine)
    }
}
