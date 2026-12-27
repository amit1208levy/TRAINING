import Charts
import SwiftUI
import TrainingCore

/// The last weeks, opened from the goals, the streak and the days on the week
/// screen: workouts against the goal, money in and out, and the balance.
struct WeeksChartView: View {
    let points: [WeekPoint]
    let streak: Int
    let weeks: WeekCalendar

    private var metNote: String {
        let met = points.filter(\.goalsAreMet).count
        return "שני היעדים הושלמו ב-\(met) מתוך \(points.count) השבועות האחרונים"
    }

    var body: some View {
        Page(picture: .light) { _ in
            ChartHeader(title: streak == 1 ? "שבוע ברצף" : "שבועות ברצף", value: "\(streak)", note: metNote)
            TitledSection("אימונים מול היעד") { workouts }
                .rise(0.1)
            TitledSection("הרווחת והוצאת") { money }
                .rise(0.18)
            TitledSection("היתרה בסוף כל שבוע") { balance }
                .rise(0.26)
        }
        .navigationTitle("השבועות האחרונים")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func label(_ point: WeekPoint) -> String {
        point.isThisWeek ? "השבוע" : weeks.shortDay(point.weekStart)
    }

    /// The workouts of each kind, one on top of the other, and a dashed step at the goal.
    private var workouts: some View {
        Chart {
            ForEach(points) { point in
                ForEach(WorkoutKind.allCases, id: \.self) { kind in
                    BarMark(x: .value("שבוע", label(point)), y: .value("אימונים", point.done[kind, default: 0]))
                        .foregroundStyle(by: .value("סוג", kind.title))
                        .cornerRadius(4)
                }
                LineMark(x: .value("שבוע", label(point)), y: .value("יעד", point.goals.run + point.goals.strength), series: .value("קו", "יעד"))
                    .interpolationMethod(.stepCenter)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    .foregroundStyle(Palette.ink.opacity(0.6))
            }
        }
        .chartForegroundStyleScale([WorkoutKind.run.title: Palette.gold, WorkoutKind.strength.title: Palette.sage])
        .modifier(ChartLook(note: "הקו המקווקו הוא היעד של כל שבוע"))
    }

    private var money: some View {
        Chart {
            ForEach(points) { point in
                BarMark(x: .value("שבוע", label(point)), y: .value("שקלים", shekelsValue(point.earned)))
                    .foregroundStyle(by: .value("סוג", "הרווחת"))
                    .position(by: .value("סוג", "הרווחת"))
                    .cornerRadius(4)
                BarMark(x: .value("שבוע", label(point)), y: .value("שקלים", shekelsValue(point.spent)))
                    .foregroundStyle(by: .value("סוג", "הוצאת"))
                    .position(by: .value("סוג", "הוצאת"))
                    .cornerRadius(4)
            }
        }
        .chartForegroundStyleScale(["הרווחת": Palette.gold, "הוצאת": Palette.rose])
        .modifier(ChartLook(note: nil))
    }

    private var balance: some View {
        Chart {
            RuleMark(y: .value("אפס", 0.0))
                .foregroundStyle(Palette.line)
            ForEach(points) { point in
                AreaMark(x: .value("שבוע", label(point)), y: .value("יתרה", shekelsValue(point.balance)))
                    .foregroundStyle(LinearGradient(colors: [Palette.gold.opacity(0.35), Palette.gold.opacity(0)], startPoint: .top, endPoint: .bottom))
                LineMark(x: .value("שבוע", label(point)), y: .value("יתרה", shekelsValue(point.balance)))
                    .foregroundStyle(Palette.goldLight)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                PointMark(x: .value("שבוע", label(point)), y: .value("יתרה", shekelsValue(point.balance)))
                    .foregroundStyle(point.balance < 0 ? Palette.rose : Palette.goldLight)
                    .symbolSize(point.isThisWeek ? 80 : 30)
            }
        }
        .modifier(ChartLook(note: nil))
    }
}

/// The last months, opened from what was earned this month.
struct MonthsChartView: View {
    let points: [MonthPoint]
    let weeks: WeekCalendar

    var body: some View {
        let month = points.last
        Page(picture: .light) { _ in
            VStack(alignment: .leading, spacing: 0) {
                Text("הרווחת ב\(month.map { weeks.month($0.monthStart) } ?? "")")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Palette.ink)
                BigAmount(amount: month?.earned ?? 0, color: Palette.goldLight)
                Text(month.map { "\($0.workouts == 1 ? "אימון אחד" : "\($0.workouts) אימונים"), והוצאת \(shekels($0.spent))" } ?? "")
                    .font(.callout)
                    .foregroundStyle(Palette.muted)
                    .padding(.top, 8)
            }
            .accessibilityElement(children: .combine)
            .rise()
            TitledSection("הרווחת והוצאת בכל חודש") { money }
                .rise(0.1)
            TitledSection("אימונים בכל חודש") { workouts }
                .rise(0.18)
        }
        .navigationTitle("החודשים האחרונים")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var money: some View {
        Chart {
            ForEach(points) { point in
                BarMark(x: .value("חודש", weeks.shortMonth(point.monthStart)), y: .value("שקלים", shekelsValue(point.earned)))
                    .foregroundStyle(by: .value("סוג", "הרווחת"))
                    .position(by: .value("סוג", "הרווחת"))
                    .cornerRadius(4)
                BarMark(x: .value("חודש", weeks.shortMonth(point.monthStart)), y: .value("שקלים", shekelsValue(point.spent)))
                    .foregroundStyle(by: .value("סוג", "הוצאת"))
                    .position(by: .value("סוג", "הוצאת"))
                    .cornerRadius(4)
            }
        }
        .chartForegroundStyleScale(["הרווחת": Palette.gold, "הוצאת": Palette.rose])
        .modifier(ChartLook(note: nil))
    }

    private var workouts: some View {
        Chart {
            ForEach(points) { point in
                BarMark(x: .value("חודש", weeks.shortMonth(point.monthStart)), y: .value("אימונים", point.workouts))
                    .foregroundStyle(Palette.goldFill)
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        if point.workouts > 0 {
                            Text(verbatim: "\(point.workouts)")
                                .font(.footnote)
                                .monospacedDigit()
                                .foregroundStyle(Palette.muted)
                        }
                    }
            }
        }
        .modifier(ChartLook(note: nil))
    }
}

/// The top of a chart screen: what it is about, and one large number.
private struct ChartHeader: View {
    let title: String
    let value: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
            Text(verbatim: value)
                .font(.huge)
                .monospacedDigit()
                .foregroundStyle(Palette.bright)
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .padding(.vertical, -6)
            Text(note)
                .font(.callout)
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .accessibilityElement(children: .combine)
        .rise()
    }
}

/// The same frame, axes and card for every chart.
private struct ChartLook: ViewModifier {
    let note: String?

    func body(content: Content) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            content
                .chartLegend(position: .top, alignment: .leading)
                .chartXAxis {
                    AxisMarks { _ in
                        AxisValueLabel()
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisGridLine()
                            .foregroundStyle(Palette.line)
                        AxisValueLabel()
                            .font(.footnote)
                            .foregroundStyle(Palette.muted)
                    }
                }
                .frame(height: 200)
            if let note { Note(note) }
        }
        .padding(24)
        .card()
    }
}

/// Shekels as a number for the axis of a chart.
private func shekelsValue(_ amount: Agorot) -> Double { Double(amount) / 100 }
