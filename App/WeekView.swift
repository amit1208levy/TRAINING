import SwiftUI
import TrainingCore

/// The balance, the goals, the weeks behind and the workouts of this week.
struct WeekView: View {
    let summary: WeekSummary
    let history: History
    let weeks: WeekCalendar
    let now: Date

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(weeks.range(from: summary.weekStart, to: summary.lastDay))
                            .font(.subheadline)
                            .foregroundStyle(Palette.muted)
                            .padding(.horizontal, 4)
                            .rise()
                        WithTile {
                            BalanceCard(summary: summary)
                        } tile: {
                            BonusTile(summary: summary)
                        }
                        .rise(0.05)
                    }
                    TitledSection("יעדים") { GoalCards(summary: summary) }
                        .rise(0.1)
                    TitledSection("רצף") {
                        WithTile {
                            Heatmap(history: history, weeks: weeks, now: now)
                        } tile: {
                            VStack(spacing: 10) {
                                streak
                                month
                            }
                        }
                    }
                    .rise(0.15)
                    TitledSection("האימונים השבוע") { workouts }
                        .rise(0.2)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .bottomBarInset()
            .background(Palette.page)
            .navigationTitle("השבוע")
        }
    }

    // MARK: The weeks behind

    private var streak: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(history.streak)")
                .font(.serif(30, relativeTo: .title))
                .monospacedDigit()
            Text(history.streak == 1 ? "שבוע ברצף" : "שבועות ברצף")
                .font(.caption.weight(.medium))
        }
        .foregroundStyle(Palette.rose)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxHeight: .infinity)
        .card(Palette.wine, edge: Palette.rose.opacity(0.14))
        .accessibilityElement(children: .combine)
    }

    private var month: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(shekels(history.earnedThisMonth))
                .font(.serif(26, relativeTo: .title2))
                .monospacedDigit()
                .foregroundStyle(Palette.gold)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text("הרווחת ב\(weeks.month(now))")
                .font(.caption)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxHeight: .infinity)
        .card(Palette.smoke)
        .accessibilityElement(children: .combine)
    }

    // MARK: Workouts

    @ViewBuilder private var workouts: some View {
        if summary.workouts.isEmpty {
            Text("עוד אין אימונים השבוע. אחרי אימון לוחצים על + ובוחרים צילום מסך מ-Strava.")
                .font(.subheadline)
                .foregroundStyle(Palette.muted)
                .padding(16)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(summary.workouts.reversed()) { item in
                    row(item)
                    if item.id != summary.workouts.first?.id {
                        RowDivider()
                    }
                }
            }
            .card()
        }
    }

    private func row(_ item: CountedWorkout) -> some View {
        HStack(spacing: 12) {
            KindIcon(kind: item.workout.kind, size: 40, corner: 13)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.workout.title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Text(weeks.weekday(item.workout.startedAt) + (item.hasBonus ? ", פי 1.5" : ""))
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 8)
            Text(plusShekels(item.amount))
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.gold)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }
}

/// What is left to spend, and how much of the week's money that is.
private struct BalanceCard: View {
    let summary: WeekSummary

    private var available: Agorot { summary.carriedOver + summary.earned }

    private var part: Double {
        available > 0 ? min(1, max(0, Double(summary.balance) / Double(available))) : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: "banknote")
                    .foregroundStyle(Palette.gold)
                    .accessibilityHidden(true)
                Text(summary.balance < 0 ? "הוצאת יותר מהתקציב" : "נשאר לך להוציא")
            }
            .font(.footnote)
            .foregroundStyle(Palette.muted)

            BigAmount(amount: summary.balance, color: summary.balance < 0 ? Palette.rose : Palette.ink)

            Spacer(minLength: 0)

            if available > 0 {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 6) {
                        Text("מתוך \(shekels(available)) השבוע")
                        Spacer(minLength: 0)
                        Text(part.formatted(.percent.precision(.fractionLength(0)).locale(.app)))
                            .fontWeight(.semibold)
                            .foregroundStyle(Palette.gold)
                    }
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
                    ProgressLine(part: part)
                }
            } else {
                Text("כל אימון מוסיף ליתרה")
                    .font(.caption)
                    .foregroundStyle(Palette.muted)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .hero()
        .accessibilityElement(children: .combine)
    }
}

/// The gold bar under the balance, filling from the start of the line.
private struct ProgressLine: View {
    let part: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFilled = false

    var body: some View {
        GeometryReader { area in
            Capsule()
                .fill(Palette.ink.opacity(0.1))
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(Palette.gold)
                        .frame(width: area.size.width * (isFilled || reduceMotion ? part : 0))
                        .shadow(color: Palette.gold.opacity(0.45), radius: 5)
                }
        }
        .frame(height: 4)
        .animation(.snappy, value: part)
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.9).delay(0.5)) { isFilled = true }
        }
        .accessibilityHidden(true)
    }
}

/// When workouts start to pay one and a half times.
private struct BonusTile: View {
    let summary: WeekSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("הבונוס")
                .font(.caption.weight(.semibold))
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "×1.5".leftToRight)
                    .font(.serif(34, relativeTo: .title))
                    .monospacedDigit()
                Text(summary.bonusNote)
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(Palette.goldInk)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(alignment: .topTrailing) {
            Bubbles()
                .padding(.top, -48)
                .padding(.trailing, -44)
        }
        .background(Palette.goldFill)
        .clipShape(.rect(cornerRadius: 24))
        .shadow(color: Palette.gold.opacity(0.22), radius: 14, y: 10)
        .accessibilityElement(children: .combine)
    }
}

/// Circles drifting in a corner of the bonus tile.
private struct Bubbles: View {
    @State private var isUp = false

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.3), lineWidth: 1.5).frame(width: 96, height: 96)
            Circle().stroke(.white.opacity(0.42), lineWidth: 1.5).frame(width: 68, height: 68)
            Circle().fill(.white.opacity(0.22)).frame(width: 40, height: 40)
        }
        .frame(width: 120, height: 120)
        .offset(y: isUp ? -5 : 0)
        .rotationEffect(.degrees(isUp ? -4 : 0))
        .animateForever(.easeInOut(duration: 3).repeatForever(autoreverses: true)) { isUp = true }
        .accessibilityHidden(true)
    }
}

/// The two goals, each with a ring that fills as workouts are done.
private struct GoalCards: View {
    let summary: WeekSummary

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        layout {
            ForEach(WorkoutKind.allCases, id: \.self) { card($0) }
        }
        // Both cards are as tall as the taller one.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func card(_ kind: WorkoutKind) -> some View {
        let done = summary.done[kind, default: 0], goal = summary.goals[kind]
        let isDone = goal > 0 && done >= goal
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                KindIcon(kind: kind)
                Text(kind.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: 4)
                if goal > 0 {
                    GoalRing(
                        done: done, goal: goal,
                        color: isDone ? Palette.sageRing : Palette.gold,
                        track: isDone ? Palette.sage.opacity(0.14) : Palette.ink.opacity(0.09)
                    )
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(verbatim: "\(done)")
                    .font(.serif(30, relativeTo: .title))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                if goal > 0 {
                    Text(verbatim: "מתוך \(goal)")
                        .font(.footnote)
                        .foregroundStyle(isDone ? Palette.sage : Palette.muted)
                }
            }
            Text(summary.note(for: kind))
                .font(.footnote.weight(.medium))
                .foregroundStyle(goal == 0 ? Palette.muted : isDone ? Palette.sage : Palette.gold)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
        .card(isDone ? Palette.olive : Palette.card, edge: isDone ? Palette.sage.opacity(0.14) : Palette.line)
        .accessibilityElement(children: .combine)
    }
}

/// A square for every day of the last four weeks: the more a day earned, the brighter.
private struct Heatmap: View {
    let history: History
    let weeks: WeekCalendar
    let now: Date

    /// 0 for a day without workouts, then 1 to 4 by what the day earned.
    private var levels: [Int] {
        let most = history.days.map(\.earned).max() ?? 0
        return history.days.map { day in
            guard day.workouts > 0 else { return 0 }
            guard most > 0 else { return 1 }
            return max(1, min(4, Int((4 * Double(day.earned) / Double(most)).rounded(.up))))
        }
    }

    var body: some View {
        let levels = levels
        let calendar = weeks.calendar
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "calendar")
                    .foregroundStyle(Palette.label)
                    .accessibilityHidden(true)
                Text("ארבעת השבועות האחרונים")
                    .foregroundStyle(Palette.ink)
            }
            .font(.subheadline.weight(.semibold))

            Grid(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(0..<(history.days.count / 7), id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { weekday in
                            let index = week * 7 + weekday
                            let day = history.days[index].day
                            cell(level: levels[index], isFuture: day > now, isToday: calendar.isDate(day, inSameDayAs: now))
                                .pop(0.35 + Double(index) * 0.018)
                        }
                    }
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("ימי אימון בארבעת השבועות האחרונים")
            .accessibilityValue(history.activeDaysNote)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    todayChip
                    Spacer(minLength: 0)
                    scale
                }
                VStack(alignment: .leading, spacing: 6) {
                    todayChip
                    scale
                }
            }
        }
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
        .card()
    }

    private func cell(level: Int, isFuture: Bool, isToday: Bool) -> some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(isFuture ? Color.clear : Palette.heat[level])
            .overlay {
                if isFuture {
                    RoundedRectangle(cornerRadius: 6)
                        .strokeBorder(Palette.ink.opacity(0.16), style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
                }
            }
            .frame(width: 20, height: 20)
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 9.5)
                        .strokeBorder(Palette.gold, lineWidth: 1.5)
                        .padding(-3.5)
                }
            }
    }

    private var todayChip: some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 3)
                .strokeBorder(Palette.gold, lineWidth: 1.5)
                .frame(width: 9, height: 9)
            Text("היום")
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(Palette.gold)
        .padding(.horizontal, 8)
        .frame(minHeight: 22)
        .background(Palette.gold.opacity(0.14), in: .capsule)
        .accessibilityHidden(true)
    }

    private var scale: some View {
        HStack(spacing: 3) {
            Text("פחות")
            ForEach(Palette.heat.indices, id: \.self) { level in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Palette.heat[level])
                    .frame(width: 9, height: 9)
            }
            Text("יותר")
        }
        .font(.caption2)
        .foregroundStyle(Palette.muted)
        .accessibilityHidden(true)
    }
}
