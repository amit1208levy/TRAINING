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
            ScrollViewReader { scroll in
                screen
                    .onChange(of: isTyping) {
                        guard isTyping, let editing else { return }
                        Task {
                            // Once the keyboard is up, the whole form moves above it.
                            try? await Task.sleep(for: .seconds(0.4))
                            withAnimation(.snappy) { scroll.scrollTo(editing, anchor: .center) }
                        }
                    }
            }
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var screen: some View {
        Page(picture: .light) { _ in
            VStack(alignment: .leading, spacing: 24) {
                ScreenHeader(
                    state: StatePill(isApplePayConnected: isConnected),
                    side: weeks.range(from: summary.weekStart, to: summary.lastDay),
                    title: "הוצאת השבוע", amount: summary.spent
                )
                chart
                    .rise(0.2)
            }
            TitledSection("תשלומים") {
                payments
                Note("תשלומי Apple Pay בהצמדה נרשמים כאן לבד. קניות באינטרנט, מזומן וביט לא נספרים. כדי לתקן סכום לוחצים על התשלום.")
            }
            .rise(0.28)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: The week

    /// One bar for every day of the week, and what is left to spend.
    private var chart: some View {
        // Small amounts stay small, rather than filling the bar.
        let highest = max(2000, summary.spentByDay.map(\.spent).max() ?? 0)
        let isOver = summary.balance < 0
        return VStack(spacing: 0) {
            HStack(alignment: .bottom, spacing: 8) {
                ForEach(Array(summary.spentByDay.enumerated()), id: \.element.id) { order, day in
                    DayBar(
                        day: day, part: Double(day.spent) / Double(highest),
                        isToday: weeks.calendar.isDate(day.day, inSameDayAs: now), order: order, weeks: weeks
                    )
                }
            }
            RowDivider()
                .padding(.vertical, 16)
            HStack(spacing: 16) {
                Text(isOver ? "הוצאת יותר מהתקציב" : "נשאר לך להוציא")
                    .foregroundStyle(Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(shekels(summary.balance))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(isOver ? Palette.rose : Palette.ink)
            }
            .font(.callout)
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 16)
        .card()
    }

    // MARK: Payments

    @ViewBuilder private var payments: some View {
        if !isConnected {
            VStack(alignment: .leading, spacing: 16) {
                Text("מחברים את Apple Pay פעם אחת, ומאז כל תשלום נרשם כאן לבד.")
                    .font(.callout)
                    .foregroundStyle(Palette.ink)
                NavigationLink {
                    ApplePayGuide(lastPayment: nil)
                } label: {
                    OutlineLabel("איך מחברים")
                }
                .buttonStyle(Pressable())
            }
            .padding(24)
            .card()
        } else if summary.expenses.isEmpty {
            Text("עוד אין תשלומים השבוע.")
                .font(.callout)
                .foregroundStyle(Palette.muted)
                .padding(24)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(summary.expenses) { expense in
                    row(expense)
                    if editing == expense.id { form(for: expense).id(expense.id) }
                    if expense.id != summary.expenses.last?.id {
                        RowDivider()
                    }
                }
            }
            .padding(.horizontal, 8)
            .card()
        }
    }

    private func row(_ expense: Expense) -> some View {
        Button {
            draft = expense.amount.map(editableShekels) ?? ""
            withAnimation(.snappy) { editing = editing == expense.id ? nil : expense.id }
        } label: {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(expense.merchant.isEmpty ? "תשלום" : expense.merchant)
                        .font(.callout.weight(.medium))
                        .foregroundStyle(Palette.ink)
                    Text(details(of: expense))
                        .font(.footnote)
                        .foregroundStyle(Palette.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let amount = expense.amount {
                    Text(amount > 0 ? shekels(-amount) : shekels(0))
                        .font(.callout.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(amount > 0 ? Palette.ink : Palette.muted)
                } else if editing != expense.id {
                    OutlineLabel("הוספת סכום")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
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
                    .font(.callout)
                    .foregroundStyle(Palette.ink)
                TextField("0", text: $draft)
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .font(.callout)
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Palette.track, in: .capsule)
                    .overlay { Capsule().strokeBorder(isWrong ? Palette.error : Palette.goldLine, lineWidth: 1) }
                    .accessibilityLabel("סכום בשקלים")
                    .onAppear { isTyping = true }
                Button {
                    if let amount, store.change({ $0.setAmount(amount, forExpense: expense.id) }) {
                        withAnimation(.snappy) { editing = nil }
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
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
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
        .transition(.opacity)
    }
}

/// A day's spending as a bar that grows from the bottom.
private struct DayBar: View {
    private static let height: CGFloat = 80

    let day: DayTotal
    /// The day's spending out of the highest day of the week, from 0 to 1.
    let part: Double
    let isToday: Bool
    let order: Int
    let weeks: WeekCalendar

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGrown = false

    var body: some View {
        let height = isGrown || reduceMotion ? max(8, Self.height * part) : 8
        VStack(spacing: 8) {
            Text(day.spent > 0 ? amountNumber(day.spent) : " ")
                .foregroundStyle(Palette.goldLight)
            bar
                .frame(height: height)
                .frame(height: Self.height, alignment: .bottom)
            Text(weeks.weekdayLetter(day.day))
                .fontWeight(isToday ? .semibold : .regular)
                .foregroundStyle(isToday ? Palette.goldLight : Palette.muted)
        }
        .font(.footnote)
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: day.spent)
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.85).delay(0.3 + Double(order) * 0.06)) { isGrown = true }
        }
        .accessibilityElement()
        .accessibilityLabel(weeks.weekday(day.day))
        .accessibilityValue(shekels(day.spent))
    }

    @ViewBuilder private var bar: some View {
        let outline = RoundedRectangle(cornerRadius: 8)
        if day.spent > 0 {
            outline
                .fill(Palette.bar)
                .shadow(color: Palette.gold.opacity(0.3), radius: 12)
        } else {
            outline.fill(Palette.raised)
        }
    }
}
