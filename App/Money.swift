import Foundation
import TrainingCore

/// "40 ₪", or "50.05 ₪" when there are agorot.
func shekels(_ amount: Agorot) -> String {
    (Decimal(amount) / 100).formatted(.currency(code: "ILS").precision(.fractionLength(amount % 100 == 0 ? 0 : 2)))
}
