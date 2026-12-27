import Foundation

/// Money is kept in agorot, as whole numbers, so sums are always exact.
public typealias Agorot = Int

public enum WorkoutKind: String, Codable, CaseIterable, Sendable {
    case run, strength
}

/// A workout as read from a screenshot.
public struct Workout: Codable, Equatable, Sendable {
    public let kind: WorkoutKind
    public let startedAt: Date
    public let distanceMeters: Int?

    public init(kind: WorkoutKind, startedAt: Date, distanceMeters: Int? = nil) {
        self.kind = kind
        self.startedAt = startedAt
        self.distanceMeters = distanceMeters
    }
}

/// How many workouts of each kind to do in a week. Zero means no goal.
public struct Goals: Codable, Equatable, Sendable {
    public static let allowed = 0...14
    public let run: Int
    public let strength: Int

    public init(run: Int, strength: Int) {
        self.run = Self.clamp(run)
        self.strength = Self.clamp(strength)
    }

    public subscript(kind: WorkoutKind) -> Int { kind == .run ? run : strength }

    private static func clamp(_ value: Int) -> Int { min(allowed.upperBound, max(allowed.lowerBound, value)) }
}

public enum RunPay: Codable, Equatable, Sendable {
    case fixed(Agorot)
    case perKilometer(Agorot)
}

/// What a workout is worth. Strength workouts have no distance, so their
/// amount is always fixed.
public struct PayRules: Codable, Equatable, Sendable {
    public let run: RunPay
    public let strength: Agorot

    public static let allowed = 0...100_000

    public init(run: RunPay, strength: Agorot) {
        switch run {
        case .fixed(let amount): self.run = .fixed(Self.clamp(amount))
        case .perKilometer(let amount): self.run = .perKilometer(Self.clamp(amount))
        }
        self.strength = Self.clamp(strength)
    }

    private static func clamp(_ value: Int) -> Int { min(allowed.upperBound, max(allowed.lowerBound, value)) }
}

/// What happens when more was spent than earned.
public enum OverspendPolicy: String, Codable, CaseIterable, Sendable {
    case goNegative
    case clearAtWeekEnd
    case stopAtZero
}

/// A payment: one Apple Pay recorded by itself, or one typed in by hand.
/// `amount` is nil when an Apple Pay payment arrived without a usable amount;
/// it does not count until someone fills it in.
public struct Expense: Codable, Equatable, Identifiable, Sendable {
    /// Whether a typed amount was missing before, or replaced the one that arrived.
    public enum TypedAmount: String, Codable, Sendable { case added, corrected }

    public static let maxAmount: Agorot = 10_000_000
    public static let maxTextLength = 80

    public let id: UUID
    public let paidAt: Date
    public let merchant: String
    public internal(set) var amount: Agorot?
    /// What arrived in place of a usable amount, such as "US$5.00".
    public let unreadAmount: String?
    /// Nil while the amount is the one that arrived with the payment.
    public internal(set) var typedAmount: TypedAmount?
    /// How it was paid. Nil for Apple Pay, as in files from before payments could be typed in.
    public let method: PaymentMethod?

    /// Typed in by hand rather than recorded from Apple Pay.
    public var isManual: Bool { method != nil }

    public init(id: UUID = UUID(), paidAt: Date, merchant: String, amount: Agorot?) {
        self.init(id: id, paidAt: paidAt, merchant: merchant, amount: amount, unreadAmount: nil, method: nil)
    }

    /// A payment as Shortcuts passes it on, with the amount as text.
    public init(paidAt: Date, merchant: String?, amountText: String?) {
        let amount = amountText.flatMap(agorot(from:)).flatMap { $0 > 0 ? $0 : nil }
        let unread = amount == nil ? Self.clean(amountText ?? "") : ""
        self.init(id: UUID(), paidAt: paidAt, merchant: merchant ?? "", amount: amount, unreadAmount: unread.isEmpty ? nil : unread, method: nil)
    }

    /// A payment typed in by hand, such as a transfer in Bit. Nil when the
    /// amount is not between one agora and `maxAmount`.
    public init?(id: UUID = UUID(), paidAt: Date, title: String, amount: Agorot, method: PaymentMethod) {
        guard (1...Self.maxAmount).contains(amount) else { return nil }
        self.init(id: id, paidAt: paidAt, merchant: title, amount: amount, unreadAmount: nil, method: method)
    }

    private init(id: UUID, paidAt: Date, merchant: String, amount: Agorot?, unreadAmount: String?, method: PaymentMethod?) {
        self.id = id
        self.paidAt = paidAt
        self.merchant = Self.clean(merchant)
        self.amount = amount.flatMap { (1...Self.maxAmount).contains($0) ? $0 : nil }
        self.unreadAmount = unreadAmount
        self.method = method
    }

    private static func clean(_ text: String) -> String {
        let visible = text.unicodeScalars.map { CharacterSet.controlCharacters.contains($0) ? " " : String($0) }.joined()
        let words = visible.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return String(words.prefix(maxTextLength))
    }
}

/// How a payment typed in by hand was made. Apple Pay payments are recorded by themselves.
public enum PaymentMethod: String, Codable, CaseIterable, Sendable {
    case bit, cash, transfer, card, other
}
