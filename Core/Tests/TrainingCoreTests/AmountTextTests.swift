import XCTest
@testable import TrainingCore

final class AmountTextTests: XCTestCase {
    func testShekels() {
        let amounts = [
            "12.90 ₪": 1290, "₪12.90": 1290, "\u{200F}12.90 \u{200F}₪": 1290, "12.90\u{00A0}₪": 1290, "ILS 12.90": 1290, "12.90 ש״ח": 1290,
            "12": 1200, "12.5": 1250, "12,50 ₪": 1250, "0.05 ₪": 5, "0": 0, "007": 700,
            "1,234 ₪": 123_400, "1,234.50 ₪": 123_450, "1234.50": 123_450, "100,000 ₪": 10_000_000,
        ]
        for (text, amount) in amounts { XCTAssertEqual(agorot(from: text), amount, text) }
    }

    func testAnythingElseIsNotGuessed() {
        for text in ["", " ", "₪", "$12.90", "US$5.00", "12.90 €", "-12.90 ₪", "\u{200E}-12.90 ₪", "12.905", "1.234", "1.234,50", "1,23,456", "12.",
                     ".50", "12.90 ₪ 3", "1 2 ₪ x", "שתים עשרה", "100,000.01 ₪", "99999999999999999999", "1e3", "١٢"] {
            XCTAssertNil(agorot(from: text), text)
        }
    }
}
