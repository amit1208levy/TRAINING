import Foundation
import TrainingCore

extension Locale {
    /// The app is in Hebrew on every phone, so its numbers and dates are too.
    static let app = Locale(identifier: "he_IL")
}

/// "40 ₪", or "50.05 ₪" when there are agorot.
func shekels(_ amount: Agorot) -> String {
    (Decimal(amount) / 100).formatted(.currency(code: "ILS").precision(.fractionLength(amount % 100 == 0 ? 0 : 2)).locale(.app))
}

/// "+26 ₪", for money that a workout adds.
func plusShekels(_ amount: Agorot) -> String {
    (Decimal(amount) / 100).formatted(
        .currency(code: "ILS").precision(.fractionLength(amount % 100 == 0 ? 0 : 2)).sign(strategy: .always()).locale(.app)
    )
}

/// "86.60" or "1,234": an amount without the ₪, for showing it large with a small ₪ beside it.
func amountNumber(_ amount: Agorot, fraction: Int? = nil, plus: Bool = false) -> String {
    let style = Decimal.FormatStyle.number.precision(.fractionLength(fraction ?? (amount % 100 == 0 ? 0 : 2))).locale(.app)
    return (Decimal(amount) / 100).formatted(plus ? style.sign(strategy: .always()) : style)
}

/// "12.9", to be edited in a text field.
func editableShekels(_ amount: Agorot) -> String {
    (Decimal(amount) / 100).formatted(.number.grouping(.never).locale(.app))
}

/// "10.01 ק״מ"
func kilometers(_ meters: Int) -> String {
    (Decimal(meters) / 1000).formatted(.number.precision(.fractionLength(0...2)).locale(.app)) + " ק״מ"
}

extension WeekCalendar {
    private var style: Date.FormatStyle { Date.FormatStyle(locale: .app, calendar: calendar, timeZone: calendar.timeZone) }

    /// "יום שלישי"
    func weekday(_ date: Date) -> String { date.formatted(style.weekday(.wide)) }

    /// "ג׳"
    func weekdayLetter(_ date: Date) -> String { date.formatted(style.weekday(.narrow)) }

    /// "יום חמישי, 24 בדצמבר"
    func fullDay(_ date: Date) -> String { date.formatted(style.weekday(.wide).day().month(.wide)) }

    /// "דצמבר"
    func month(_ date: Date) -> String { date.formatted(style.month(.wide)) }

    /// "20:10"
    func time(_ date: Date) -> String { date.formatted(style.hour().minute()) }

    /// "20–26 בדצמבר", or "27 בדצמבר – 2 בינואר"
    func range(from first: Date, to last: Date) -> String {
        let day = style.day().month(.wide)
        guard calendar.isDate(first, equalTo: last, toGranularity: .month) else {
            return "\(first.formatted(day)) – \(last.formatted(day))"
        }
        return Date.IntervalFormatStyle(locale: .app, calendar: calendar, timeZone: calendar.timeZone).day().month(.wide).format(first..<last)
    }
}

extension String {
    /// Keeps a short text such as "×1.5" in its order inside Hebrew.
    var leftToRight: String { "\u{2066}\(self)\u{2069}" }
}
