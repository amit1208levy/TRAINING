import AppIntents
import TrainingCore

/// The action that the automation in Shortcuts runs after every Apple Pay
/// payment. It works in the background, also while the phone is locked.
struct RecordExpense: AppIntent {
    static let title: LocalizedStringResource = "רישום הוצאה"
    static let description = IntentDescription("רושם תשלום ומוריד אותו מהיתרה.")
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    // Text and not a number, and never required: when a payment arrives without
    // a usable amount it is still recorded, and the amount is filled in later.
    @Parameter(title: "סכום") var amount: String?
    @Parameter(title: "שם העסק") var merchant: String?

    static var parameterSummary: some ParameterSummary {
        Summary("רישום הוצאה של \(\.$amount) ב-\(\.$merchant)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        do {
            try Store.shared.updatePayments { $0.add(Expense(paidAt: .now, merchant: merchant, amountText: amount)) }
        } catch is Store.NotSetUp {
            throw Problem.notSetUp
        } catch {
            throw Problem.notSaved
        }
        return .result()
    }

    enum Problem: Error, CustomLocalizedStringResourceConvertible {
        case notSetUp, notSaved

        var localizedStringResource: LocalizedStringResource {
            switch self {
            case .notSetUp: "ההוצאה לא נרשמה. קודם צריך לפתוח את האפליקציה ולקבוע יעדים."
            case .notSaved: "ההוצאה לא נשמרה."
            }
        }
    }
}
