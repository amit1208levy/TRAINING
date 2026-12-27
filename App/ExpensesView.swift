import SwiftUI
import TrainingCore

/// What was spent this week, and the payments that came from Apple Pay.
struct ExpensesView: View {
    let summary: WeekSummary
    let weeks: WeekCalendar
    /// False until the first payment arrives from Shortcuts.
    let isConnected: Bool

    @Environment(Store.self) private var store
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize = 40.0
    /// The payment whose amount is being typed.
    @State private var editing: Expense.ID?
    @State private var draft = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    spending
                    TitledSection("תשלומים") {
                        payments
                        Text("תשלומי Apple Pay בהצמדה נרשמים כאן לבד. קניות באינטרנט, מזומן וביט לא נספרים. כדי לתקן סכום לוחצים על התשלום.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 16)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .bottomBarInset()
            .background(Color(.systemGroupedBackground))
            .navigationTitle("הוצאות")
        }
    }

    // MARK: The week

    private var spending: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("השבוע")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        total
                        Spacer(minLength: 12)
                        left
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        total
                        left
                    }
                }
            }
            bars
        }
        .padding(20)
        .card()
    }

    private var total: some View {
        Text(shekels(summary.spent))
            .font(.system(size: totalSize, weight: .bold))
            .contentTransition(.numericText())
    }

    private var left: some View {
        Text(summary.balance < 0 ? "חריגה של \(shekels(-summary.balance))" : "נשארו \(shekels(summary.balance))")
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    /// One bar for every day of the week.
    private var bars: some View {
        let height: CGFloat = 88
        let highest = CGFloat(max(1, summary.spentByDay.map(\.spent).max() ?? 0))
        return HStack(alignment: .bottom, spacing: 10) {
            ForEach(summary.spentByDay) { day in
                VStack(spacing: 6) {
                    UnevenRoundedRectangle(topLeadingRadius: 6, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 6)
                        .fill(day.spent > 0 ? Color.primary : Color(.systemGray5))
                        .frame(height: day.spent > 0 ? max(8, height * CGFloat(day.spent) / highest) : 4)
                        .frame(height: height, alignment: .bottom)
                    Text(weeks.weekdayLetter(day.day))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement()
                .accessibilityLabel(weeks.weekday(day.day))
                .accessibilityValue(shekels(day.spent))
            }
        }
        .animation(.snappy, value: summary.spentByDay)
    }

    // MARK: Payments

    @ViewBuilder private var payments: some View {
        if !isConnected {
            VStack(alignment: .leading, spacing: 12) {
                Text("מחברים את Apple Pay פעם אחת, ומאז כל תשלום נרשם כאן לבד.")
                NavigationLink("איך מחברים") { ApplePayGuide(lastPayment: nil) }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
                    .fontWeight(.semibold)
            }
            .padding(16)
            .card()
        } else if summary.expenses.isEmpty {
            Text("עוד אין תשלומים השבוע.")
                .foregroundStyle(.secondary)
                .padding(16)
                .card()
        } else {
            VStack(spacing: 0) {
                ForEach(summary.expenses) { expense in
                    row(expense)
                    if editing == expense.id { form(for: expense) }
                    if expense.id != summary.expenses.last?.id {
                        Divider().padding(.leading, 68)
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
                initial(of: expense.merchant)
                VStack(alignment: .leading, spacing: 2) {
                    Text(expense.merchant.isEmpty ? "תשלום" : expense.merchant)
                        .fontWeight(.medium)
                    Text(details(of: expense))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                if let amount = expense.amount {
                    Text(shekels(amount))
                        .fontWeight(.semibold)
                } else {
                    Text("הוספת סכום")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(.systemGray5), in: .capsule)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("הוספה או תיקון של הסכום")
    }

    private func initial(of merchant: String) -> some View {
        Group {
            if let letter = merchant.first(where: \.isLetter) {
                Text(verbatim: letter.uppercased())
            } else {
                Image(systemName: "creditcard")
            }
        }
        .font(.system(size: 17, weight: .semibold))
        .frame(width: 40, height: 40)
        .background(Color(.systemGray5), in: .rect(cornerRadius: 12))
        .accessibilityHidden(true)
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
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("כמה שילמת?")
                    .font(.subheadline)
                TextField("0", text: $draft)
                    .keyboardType(.decimalPad)
                    .focused($isTyping)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(Color(.systemGray5), in: .rect(cornerRadius: 12))
                    .accessibilityLabel("סכום בשקלים")
                    .onAppear { isTyping = true }
                Button {
                    if let amount, store.change({ $0.setAmount(amount, forExpense: expense.id) }) {
                        withAnimation(.snappy) { editing = nil }
                    }
                } label: {
                    Text("שמירה")
                        .fontWeight(.semibold)
                        .foregroundStyle(Color(.systemBackground))
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .disabled(amount == nil)
            }
            Text("אם התשלום לא עבר, כותבים 0.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
    }
}
