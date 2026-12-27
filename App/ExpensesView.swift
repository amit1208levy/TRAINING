import SwiftUI
import TrainingCore

/// What was spent this week, and the payments that came from Apple Pay.
struct ExpensesView: View {
    let summary: WeekSummary
    let weeks: WeekCalendar
    let now: Date
    /// False until the first payment arrives from Shortcuts.
    let isConnected: Bool

    @Environment(Store.self) private var store
    /// The payment whose amount is being typed.
    @State private var editing: Expense.ID?
    @State private var draft = ""
    @FocusState private var isTyping: Bool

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
                        WithTile { spending } tile: { remaining }
                            .rise(0.05)
                    }
                    TitledSection("לפי ימים") { chart }
                        .rise(0.1)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            SectionLabel("תשלומים")
                            Spacer(minLength: 8)
                            if isConnected { connected }
                        }
                        payments
                        Note("תשלומי Apple Pay בהצמדה נרשמים כאן לבד. קניות באינטרנט, מזומן וביט לא נספרים. כדי לתקן סכום לוחצים על התשלום.")
                    }
                    .rise(0.15)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
            .bottomBarInset()
            .background(Palette.page)
            .navigationTitle("הוצאות")
        }
    }

    // MARK: The week

    private var spending: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("הוצאת השבוע")
                .font(.footnote)
                .foregroundStyle(Palette.muted)
            BigAmount(amount: summary.spent, size: 42)
            Spacer(minLength: 0)
            Text(summary.paymentsNote)
                .font(.caption)
                .foregroundStyle(Palette.muted)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .hero()
        .accessibilityElement(children: .combine)
    }

    /// What is left to spend, or by how much the balance is below zero.
    private var remaining: some View {
        let isOver = summary.balance < 0
        let tone = isOver ? Palette.rose : Palette.sage
        return VStack(alignment: .leading, spacing: 8) {
            Text(isOver ? "חריגה" : "נשארו")
                .font(.caption.weight(.semibold))
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 1) {
                Text(shekels(abs(summary.balance)))
                    .font(.serif(25, relativeTo: .title2))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(isOver ? "מעבר לתקציב" : "להוציא השבוע")
                    .font(.caption)
            }
        }
        .foregroundStyle(tone)
        .padding(14)
        .frame(maxHeight: .infinity, alignment: .top)
        .card(isOver ? Palette.wine : Palette.olive, edge: tone.opacity(0.14), radius: 24)
        .accessibilityElement(children: .combine)
    }

    /// One bar for every day of the week.
    private var chart: some View {
        // Small amounts stay small, rather than filling the bar.
        let highest = max(2000, summary.spentByDay.map(\.spent).max() ?? 0)
        let calendar = weeks.calendar
        return HStack(alignment: .bottom, spacing: 8) {
            ForEach(Array(summary.spentByDay.enumerated()), id: \.element.id) { order, day in
                DayBar(
                    day: day, highest: highest,
                    isToday: calendar.isDate(day.day, inSameDayAs: now), isFuture: day.day > now,
                    order: order, weeks: weeks
                )
            }
        }
        .padding(14)
        .card()
    }

    // MARK: Payments

    private var connected: some View {
        HStack(spacing: 6) {
            PulseDot()
            Text("Apple Pay מחובר")
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(Palette.sage)
        .padding(.horizontal, 10)
        .frame(minHeight: 24)
        .background(Palette.sage.opacity(0.16), in: .capsule)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var payments: some View {
        if !isConnected {
            VStack(alignment: .leading, spacing: 12) {
                Text("מחברים את Apple Pay פעם אחת, ומאז כל תשלום נרשם כאן לבד.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink)
                NavigationLink {
                    ApplePayGuide(lastPayment: nil)
                } label: {
                    Text("איך מחברים")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.gold)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .background(Palette.gold.opacity(0.14), in: .capsule)
                        .overlay { Capsule().strokeBorder(Palette.gold.opacity(0.4), lineWidth: 1) }
                }
                .buttonStyle(Pressable())
            }
            .padding(16)
            .card()
        } else if summary.expenses.isEmpty {
            Text("עוד אין תשלומים השבוע.")
                .font(.subheadline)
                .foregroundStyle(Palette.muted)
                .padding(16)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(summary.expenses) { expense in
                    row(expense)
                    if editing == expense.id { form(for: expense) }
                    if expense.id != summary.expenses.last?.id {
                        RowDivider()
                    }
                }
            }
            .card()
        }
    }

    private func row(_ expense: Expense) -> some View {
        Button {
            draft = expense.amount.map(editableShekels) ?? ""
            withAnimation(.snappy) { editing = editing == expense.id ? nil : expense.id }
        } label: {
            HStack(spacing: 12) {
                MerchantTile(merchant: expense.merchant)
                VStack(alignment: .leading, spacing: 1) {
                    Text(expense.merchant.isEmpty ? "תשלום" : expense.merchant)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Palette.ink)
                    Text(details(of: expense))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let amount = expense.amount {
                    Text(amount > 0 ? shekels(-amount) : shekels(0))
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(amount > 0 ? Palette.ink : Palette.muted)
                } else if editing != expense.id {
                    Text("הוספת סכום")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Palette.gold)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Palette.gold.opacity(0.14), in: .capsule)
                        .overlay { Capsule().strokeBorder(Palette.gold.opacity(0.4), lineWidth: 1) }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minHeight: 64)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("הוספה או תיקון של הסכום")
    }

    private func details(of expense: Expense) -> String {
        let isOlder = expense.paidAt < summary.weekStart
        let day = isOlder ? weeks.fullDay(expense.paidAt) : weeks.weekday(expense.paidAt)
        guard let amount = expense.amount else {
            return "\(day), " + (expense.unreadAmount.map { "התקבל \($0)" } ?? "בלי סכום")
        }
        if amount == 0 { return "\(day), לא נספר" }
        return switch expense.typedAmount {
        case .added: "\(day), נוסף ידנית"
        case .corrected: "\(day), תוקן ידנית"
        case nil: day
        }
    }

    private func form(for expense: Expense) -> some View {
        let amount = agorot(from: draft)
        let isWrong = !draft.isEmpty && amount == nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("כמה שילמת?")
                    .font(.subheadline)
                    .foregroundStyle(Palette.ink)
                TextField("0", text: $draft)
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Palette.track, in: .rect(cornerRadius: 14))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14)
                            .strokeBorder(isWrong ? Palette.error : Palette.gold.opacity(0.55), lineWidth: 1)
                    }
                    .accessibilityLabel("סכום בשקלים")
                    .onAppear { isTyping = true }
                Button {
                    if let amount, store.change({ $0.setAmount(amount, forExpense: expense.id) }) {
                        withAnimation(.snappy) { editing = nil }
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Palette.goldInk)
                        .frame(width: 44, height: 44)
                        .background(Palette.goldFill, in: .circle)
                        .opacity(amount == nil ? 0.4 : 1)
                }
                .buttonStyle(Pressable(scale: 0.9))
                .disabled(amount == nil)
                .accessibilityLabel("שמירת הסכום")
            }
            Text(isWrong ? "צריך לכתוב סכום בשקלים, למשל 12.90." : "אם התשלום לא עבר, כותבים 0.")
                .font(.footnote)
                .foregroundStyle(isWrong ? Palette.error : Palette.muted)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
        .transition(.opacity)
    }
}

/// A day's spending as a bar that grows from the bottom.
private struct DayBar: View {
    let day: DayTotal
    let highest: Agorot
    let isToday: Bool
    let isFuture: Bool
    let order: Int
    let weeks: WeekCalendar

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGrown = false

    private var fill: Color {
        if isToday { return Palette.gold }
        if day.spent > 0 { return Palette.spent }
        return isFuture ? Palette.future : Palette.heat[0]
    }

    var body: some View {
        let height = max(4, 64 * CGFloat(day.spent) / CGFloat(highest))
        VStack(spacing: 6) {
            Text(day.spent > 0 ? amountNumber(day.spent) : " ")
                .font(.system(size: 10.5, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(isToday ? Palette.gold : Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(height: 14)
            RoundedRectangle(cornerRadius: min(8, height / 2))
                .fill(fill)
                .frame(maxWidth: 26)
                .frame(height: isGrown || reduceMotion ? height : 4)
                .shadow(color: isToday ? Palette.gold.opacity(0.4) : .clear, radius: 9)
                .frame(height: 64, alignment: .bottom)
            Text(weeks.weekdayLetter(day.day))
                .font(.caption.weight(isToday ? .bold : .regular))
                .foregroundStyle(isToday ? Palette.ink : Palette.muted)
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: day.spent)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.3 + Double(order) * 0.06)) { isGrown = true }
        }
        .accessibilityElement()
        .accessibilityLabel(weeks.weekday(day.day))
        .accessibilityValue(shekels(day.spent))
    }
}

/// The first letter of a shop, in one of the app's colors. The same shop always
/// gets the same color.
private struct MerchantTile: View {
    let merchant: String

    private var tone: Color {
        let tones = [Palette.sage, Palette.rose, Palette.gold]
        return tones[merchant.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % tones.count }]
    }

    var body: some View {
        Group {
            if let letter = merchant.first(where: \.isLetter) {
                Text(verbatim: letter.uppercased())
                    .font(.serif(19, relativeTo: .body))
            } else {
                Image(systemName: "creditcard")
                    .font(.system(size: 17, weight: .medium))
            }
        }
        .foregroundStyle(tone)
        .frame(width: 40, height: 40)
        .background(tone.opacity(0.15), in: .rect(cornerRadius: 13))
        .accessibilityHidden(true)
    }
}
