import SwiftUI
import TrainingCore

/// A payment that did not come from Apple Pay, such as a transfer in Bit,
/// typed in by hand. The same window corrects it or takes it out.
struct AddExpenseView: View {
    /// The payment typed in earlier, or nil for a new one.
    let editing: Expense?
    let weeks: WeekCalendar

    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    @State private var title: String
    @State private var method: PaymentMethod
    @State private var paidAt: Date
    @State private var isConfirmingDelete = false
    @FocusState private var isTypingAmount: Bool

    init(editing: Expense?, weeks: WeekCalendar) {
        self.editing = editing
        self.weeks = weeks
        _amountText = State(initialValue: editing?.amount.map(editableShekels) ?? "")
        _title = State(initialValue: editing?.merchant ?? "")
        _method = State(initialValue: editing?.method ?? .bit)
        _paidAt = State(initialValue: editing?.paidAt ?? .now)
    }

    private var amount: Agorot? {
        agorot(from: amountText).flatMap { (1...Expense.maxAmount).contains($0) ? $0 : nil }
    }

    private var isWrong: Bool { !amountText.isEmpty && amount == nil }

    private var screenTitle: LocalizedStringKey { editing == nil ? "הוצאה חדשה" : "תיקון הוצאה" }
    private var saveTitle: LocalizedStringKey { editing == nil ? "הוספת ההוצאה" : "שמירת השינויים" }

    var body: some View {
        NavigationStack {
            Page(picture: .light, bottomSpace: 24) { _ in
                amountField
                    .rise()
                TitledSection("איך שילמת") { methods }
                    .rise(0.08)
                TitledSection("על מה") { titleField }
                    .rise(0.14)
                TitledSection("מתי") { dateField }
                    .rise(0.2)
                if editing != nil {
                    Button(role: .destructive) {
                        isConfirmingDelete = true
                    } label: {
                        Text("מחיקת ההוצאה")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(Palette.error)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(Pressable())
                }
            }
            .bottomButton {
                MainButton(saveTitle, icon: "checkmark") { save() }
                    .disabled(amount == nil)
                    .opacity(amount == nil ? 0.5 : 1)
            }
            .navigationTitle(screenTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("ביטול") { dismiss() }
                }
            }
            .confirmationDialog("למחוק את ההוצאה?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
                Button("מחיקה", role: .destructive) { delete() }
            } message: {
                Text("הסכום יחזור ליתרה.")
            }
        }
        .onAppear { if editing == nil { isTypingAmount = true } }
    }

    private var amountField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("כמה שילמת?")
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TextField("0", text: $amountText)
                    .keyboardType(.decimalPad)
                    .focused($isTypingAmount)
                    .font(.huge)
                    .monospacedDigit()
                    .foregroundStyle(Palette.bright)
                    .accessibilityLabel("סכום בשקלים")
                Text(verbatim: "₪")
                    .font(.heading)
                    .foregroundStyle(Palette.goldLight)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .card()
            .overlay {
                RoundedRectangle(cornerRadius: 24)
                    .strokeBorder(isWrong ? Palette.error : Color.clear, lineWidth: 1)
            }
            if isWrong {
                Text("צריך לכתוב סכום בשקלים, למשל 12.90.")
                    .font(.footnote)
                    .foregroundStyle(Palette.error)
            }
        }
    }

    private var methods: some View {
        VStack(spacing: 0) {
            ForEach(PaymentMethod.allCases, id: \.self) { option in
                ChoiceRow(title: option.title, isOn: option == method) { method = option }
            }
        }
        .padding(8)
        .card()
    }

    private var titleField: some View {
        TextField("למשל: פיצה עם חברים", text: $title)
            .font(.callout)
            .foregroundStyle(Palette.ink)
            .submitLabel(.done)
            .padding(.horizontal, 24)
            .frame(minHeight: 56)
            .card()
            .onChange(of: title) {
                // The rest would be cut when it is saved anyway.
                if title.count > Expense.maxTextLength { title = String(title.prefix(Expense.maxTextLength)) }
            }
    }

    private var dateField: some View {
        DatePicker("מתי שילמת", selection: $paidAt, in: ...Date.now, displayedComponents: [.date, .hourAndMinute])
            .font(.callout)
            .foregroundStyle(Palette.ink)
            .environment(\.locale, .app)
            .padding(.horizontal, 24)
            .frame(minHeight: 56)
            .card()
    }

    private func save() {
        guard let amount,
              let expense = Expense(id: editing?.id ?? UUID(), paidAt: min(paidAt, .now), title: title, amount: amount, method: method)
        else { return }
        let isSaved = store.changePayments { ledger in
            editing == nil ? ledger.addTyped(expense, now: .now) : ledger.replace(expense, now: .now)
        }
        if isSaved { dismiss() }
    }

    private func delete() {
        guard let editing else { return }
        var isRemoved = false
        store.change { isRemoved = $0.remove(expense: editing.id) }
        if isRemoved { dismiss() }
    }
}
