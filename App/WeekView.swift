import SwiftUI
import TrainingCore

/// What is left to spend, the goals on the road to the week's end, the weeks
/// behind and the workouts of this week. The cards open charts.
struct WeekView: View {
    let ledger: Ledger
    let summary: WeekSummary
    let history: History
    let weeks: WeekCalendar
    let now: Date

    @Environment(\.dynamicTypeSize) private var typeSize

    private var hasGoals: Bool { WorkoutKind.allCases.contains { summary.goals[$0] > 0 } }

    /// What the sign at the end of the road says.
    private var sign: String? {
        guard hasGoals else { return nil }
        return summary.bonusIsOn ? "היעד הושלם" : "היעד"
    }

    private var stateTone: Color {
        guard hasGoals else { return Palette.muted }
        return summary.bonusIsOn ? Palette.sageDeep : Palette.gold
    }

    var body: some View {
        let isOver = summary.balance < 0
        NavigationStack {
            Page(picture: .road(sign: sign)) { area in
                VStack(alignment: .leading, spacing: 0) {
                    ScreenHeader(
                        state: StatePill(text: summary.goalNote, tone: stateTone),
                        side: weeks.range(from: summary.weekStart, to: summary.lastDay),
                        title: isOver ? "הוצאת יותר מהתקציב" : "נשאר לך להוציא",
                        amount: summary.balance, color: isOver ? Palette.rose : Palette.bright,
                        detail: summary.spentNote
                    )
                    Spacer(minLength: 160)
                    toWeeks { GoalsCard(summary: summary) }
                        .rise(0.24)
                }
                // The goals end just above the bar, whatever the height of the iPhone.
                .frame(minHeight: area.size.height + area.safeAreaInsets.bottom - BottomBar.space - Metrics.margin - 8)

                tiles
                TitledSection("ארבעת השבועות האחרונים") {
                    toWeeks { Heatmap(history: history, weeks: weeks, now: now) }
                }
                TitledSection("האימונים השבוע") { workouts }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    // MARK: The charts

    /// A card that opens the charts of the last weeks.
    private func toWeeks<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        NavigationLink {
            WeeksChartView(points: ledger.weekPoints(now: now), streak: history.streak, weeks: weeks)
        } label: {
            label()
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
        .accessibilityHint("פותח גרפים של השבועות האחרונים")
        .accessibilityIdentifier("weeksChart")
    }

    private func toMonths<Label: View>(@ViewBuilder _ label: () -> Label) -> some View {
        NavigationLink {
            MonthsChartView(points: ledger.monthPoints(now: now), weeks: weeks)
        } label: {
            label()
                .multilineTextAlignment(.leading)
                .contentShape(.rect)
        }
        .buttonStyle(Pressable(scale: 0.98))
        .accessibilityHint("פותח גרפים של החודשים האחרונים")
        .accessibilityIdentifier("monthsChart")
    }

    // MARK: The weeks behind

    private var tiles: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 16)) : AnyLayout(HStackLayout(spacing: 16))
        return layout {
            toWeeks { tile("\(history.streak)", history.streak == 1 ? "שבוע ברצף" : "שבועות ברצף") }
            toMonths { tile(shekels(history.earnedThisMonth), "הרווחת ב\(weeks.month(now))", color: Palette.goldLight) }
        }
    }

    private func tile(_ value: String, _ title: String, color: Color = Palette.ink) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.heading)
                .monospacedDigit()
                .foregroundStyle(color)
                .contentTransition(.numericText())
                .animation(.snappy, value: value)
            Text(title)
                .font(.footnote)
                .foregroundStyle(Palette.muted)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .card()
        .overlay(alignment: .topTrailing) { ChartMark() }
        .accessibilityElement(children: .combine)
    }

    // MARK: Workouts

    @ViewBuilder private var workouts: some View {
        if summary.workouts.isEmpty {
            Text("עוד אין אימונים השבוע. אחרי אימון לוחצים על\u{A0}+ ובוחרים צילום מסך מ-Strava.")
                .font(.callout)
                .foregroundStyle(Palette.muted)
                .padding(24)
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
            .padding(.horizontal, 8)
            .card()
        }
    }

    private func row(_ item: CountedWorkout) -> some View {
        HStack(spacing: 16) {
            KindIcon(kind: item.workout.kind)
            VStack(alignment: .leading, spacing: 0) {
                Text(item.workout.title)
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                Text(weeks.weekday(item.workout.startedAt) + (item.hasBonus ? ", פי 1.5" : ""))
                    .font(.footnote)
                    .foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
            Text(plusShekels(item.amount))
                .font(.callout.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.goldLight)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 64)
        .accessibilityElement(children: .combine)
    }
}

/// The small sign on a card that it opens a chart.
private struct ChartMark: View {
    var body: some View {
        Image(systemName: "chart.bar.xaxis")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Palette.muted)
            .padding(16)
            .accessibilityHidden(true)
    }
}

/// How far each goal is, and where the week's money came from and went to.
private struct GoalsCard: View {
    let summary: WeekSummary

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 16) {
                    ForEach(WorkoutKind.allCases, id: \.self) { kind in
                        VStack(spacing: 8) {
                            HStack(spacing: 16) {
                                title(kind)
                                Spacer(minLength: 0)
                                count(kind)
                            }
                            track(kind)
                        }
                    }
                }
                .padding(.vertical, 8)
            } else {
                // A grid, so both tracks start and end at the same places.
                Grid(horizontalSpacing: 16, verticalSpacing: 0) {
                    ForEach(WorkoutKind.allCases, id: \.self) { kind in
                        GridRow {
                            title(kind).gridColumnAlignment(.leading)
                            track(kind)
                            count(kind).gridColumnAlignment(.trailing)
                        }
                        .frame(minHeight: 48)
                    }
                }
            }
            RowDivider()
                .padding(.top, 8)
                .padding(.bottom, 16)
            Facts(facts: [
                .init(title: "הרווחת", value: shekels(summary.earned)),
                .init(title: "הוצאת", value: shekels(summary.spent)),
                .init(title: "מהשבוע שעבר", value: shekels(summary.carriedOver)),
            ])
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .card()
    }

    private func isDone(_ kind: WorkoutKind) -> Bool {
        summary.goals[kind] > 0 && summary.done[kind, default: 0] >= summary.goals[kind]
    }

    /// VoiceOver reads the whole goal here.
    private func title(_ kind: WorkoutKind) -> some View {
        Text(kind.title)
            .font(.callout.weight(.semibold))
            .foregroundStyle(Palette.ink)
            .accessibilityValue("\(summary.count(for: kind)). \(summary.note(for: kind))")
    }

    private func count(_ kind: WorkoutKind) -> some View {
        Text(summary.count(for: kind))
            .font(.footnote)
            .monospacedDigit()
            .foregroundStyle(isDone(kind) ? Palette.sage : Palette.muted)
            .lineLimit(1)
            .accessibilityHidden(true)
    }

    private func track(_ kind: WorkoutKind) -> some View {
        let done = summary.done[kind, default: 0], goal = summary.goals[kind]
        return GoalTrack(
            kind: kind,
            part: goal > 0 ? min(1, Double(done) / Double(goal)) : 0,
            color: goal == 0 ? Palette.muted : isDone(kind) ? Palette.sageDeep : Palette.gold
        )
    }
}

/// A line to the goal, with the kind of workout moving along it.
private struct GoalTrack: View {
    private static let markSize: CGFloat = 32

    let kind: WorkoutKind
    /// How much of the goal is done, from 0 to 1.
    let part: Double
    let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hasStarted = false

    var body: some View {
        GeometryReader { area in
            let start = (area.size.width - Self.markSize) * (hasStarted || reduceMotion ? part : 0)
            ZStack(alignment: .leading) {
                HorizontalLine()
                    .stroke(Palette.ink.opacity(0.42), style: StrokeStyle(lineWidth: 2, dash: [4, 5]))
                    .frame(height: 2)
                    .padding(.leading, start + Self.markSize / 2)
                Circle()
                    .strokeBorder(color, lineWidth: 2)
                    .background(Palette.page, in: .circle)
                    .frame(width: 8, height: 8)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                Capsule()
                    .fill(color)
                    .frame(width: start + Self.markSize / 2, height: 2)
                    .shadow(color: color, radius: 6)
                mark
                    .padding(.leading, start)
            }
            .frame(width: area.size.width, height: area.size.height, alignment: .leading)
        }
        .frame(height: Self.markSize)
        .animation(.spring(response: 1.1, dampingFraction: 0.9), value: part)
        .onAppear {
            withAnimation(.spring(response: 1.2, dampingFraction: 0.9).delay(0.45)) { hasStarted = true }
        }
        .accessibilityHidden(true)
    }

    private var mark: some View {
        Image(systemName: kind.icon)
            .font(.system(size: 15, weight: .semibold))
            // The runner runs in the direction of the text.
            .flipsForRightToLeftLayoutDirection(true)
            .foregroundStyle(Palette.goldInk)
            .frame(width: Self.markSize, height: Self.markSize)
            .background {
                Circle()
                    .fill(color)
                    .shadow(color: color.opacity(0.7), radius: 10)
            }
            .background {
                Circle()
                    .fill(Palette.page.opacity(0.55))
                    .padding(-4)
            }
    }
}

private struct HorizontalLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// A mark for every day of the last four weeks: the more a day earned, the brighter.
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
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(0..<(history.days.count / 7), id: \.self) { week in
                GridRow {
                    ForEach(0..<7, id: \.self) { weekday in
                        let index = week * 7 + weekday
                        let day = history.days[index].day
                        mark(level: levels[index], isFuture: day > now, isToday: calendar.isDate(day, inSameDayAs: now))
                            .pop(0.1 + Double(index) * 0.018)
                    }
                }
            }
            GridRow {
                ForEach(history.days.suffix(7)) { day in
                    let isToday = calendar.isDate(day.day, inSameDayAs: now)
                    Text(weeks.weekdayLetter(day.day))
                        .font(.footnote.weight(isToday ? .semibold : .regular))
                        .foregroundStyle(isToday ? Palette.goldLight : Palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                }
            }
        }
        .padding(24)
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("ימי אימון בארבעת השבועות האחרונים")
        .accessibilityValue(history.activeDaysNote)
    }

    private func mark(level: Int, isFuture: Bool, isToday: Bool) -> some View {
        Capsule()
            .fill(isFuture ? Color.clear : Palette.heat[level])
            .shadow(color: level == 4 ? Palette.gold.opacity(0.36) : .clear, radius: 8)
            .overlay {
                if isToday {
                    Capsule().strokeBorder(Palette.gold, lineWidth: 2)
                } else if isFuture {
                    Capsule().strokeBorder(Palette.ink.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 16)
    }
}
