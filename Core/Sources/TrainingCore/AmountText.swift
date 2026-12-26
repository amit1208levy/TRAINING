import Foundation

/// Reads an amount of shekels: "12.90 ₪", "₪1,234.50" or "12". Returns nil for
/// anything else, such as another currency, so a wrong amount is never counted.
public func agorot(from text: String) -> Agorot? {
    var digits = text.uppercased()
    // Hebrew amounts come with invisible marks that set the direction of the text.
    digits.unicodeScalars.removeAll { $0.properties.isWhitespace || $0.properties.generalCategory == .format }
    for sign in ["₪", "ILS", "NIS", "ש״ח", "ש\"ח"] { digits = digits.replacingOccurrences(of: sign, with: "") }

    let plain = #/([0-9]+)(?:[.,]([0-9]{1,2}))?/#
    let withThousands = #/([0-9]{1,3}(?:,[0-9]{3})+)(?:\.([0-9]{1,2}))?/#
    guard let match = digits.wholeMatch(of: plain) ?? digits.wholeMatch(of: withThousands),
          let shekels = Int(match.1.filter { $0 != "," }), shekels <= Expense.maxAmount / 100 else { return nil }
    let fraction = match.2.map { $0.count == 1 ? $0 + "0" : $0 } ?? "00"
    let amount = shekels * 100 + (Int(fraction) ?? 0)
    return amount <= Expense.maxAmount ? amount : nil
}
