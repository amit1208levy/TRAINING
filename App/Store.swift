import Foundation
import Observation
import TrainingCore

/// The app's data. The screens and the Apple Pay action share it, so both
/// always see the same money.
@MainActor @Observable
final class Store {
    enum Status: Equatable {
        case firstUse
        case ready(Ledger)
        /// There is saved data, but it can't be read right now.
        case unreadable
    }

    struct NotSetUp: Error {}

    static let shared: Store = {
        #if DEBUG
        if let sample = SampleData.file() { return Store(file: sample) }
        #endif
        return Store(file: LedgerFile(in: .applicationSupportDirectory))
    }()

    private(set) var status = Status.firstUse
    /// The moment the screens show.
    private(set) var now = Date.now
    /// Set when a change made on the screen could not be saved.
    var saveFailed = false

    /// The light in the pictures, by the iPhone's clock.
    var light: DayPart {
        #if DEBUG
        if let light = SampleData.light { return light }
        #endif
        return DayPart(hour: Calendar.current.component(.hour, from: now))
    }

    @ObservationIgnored private let file: LedgerFile

    init(file: LedgerFile) {
        self.file = file
        load()
    }

    func load() {
        do {
            status = try file.load().map { .ready($0) } ?? .firstUse
        } catch {
            status = .unreadable
        }
        now = .now
    }

    /// Called when the app opens and when a new day starts.
    func refresh() {
        // A payment can start the app before the phone was first unlocked, when files can't be opened yet.
        if status == .unreadable { load() } else { now = .now }
    }

    func start(plan: BudgetPlan) {
        save(Ledger(plan: plan))
    }

    /// Keeps the unreadable data under another name and starts over.
    func startOver() {
        do {
            try file.setAside()
            status = .firstUse
        } catch {
            saveFailed = true
        }
    }

    /// Changes the ledger and saves it. If saving fails nothing changes, so
    /// what the screens show is always also on the device.
    @discardableResult
    func update<Result>(_ change: (inout Ledger) throws -> Result) throws -> Result {
        if status == .unreadable { load() }
        if status == .unreadable { throw LedgerFile.Problem.unreadable }
        guard case .ready(var ledger) = status else { throw NotSetUp() }
        let result = try change(&ledger)
        try file.save(ledger)
        status = .ready(ledger)
        now = .now
        return result
    }

    /// Changes the payments and saves them. When the change took more than was
    /// left, the overspending notification goes out.
    @discardableResult
    func updatePayments<Result>(_ change: (inout Ledger) throws -> Result) throws -> Result {
        var overspent = false
        let result = try update { (ledger: inout Ledger) throws -> Result in
            let before = ledger
            let result = try change(&ledger)
            let after = ledger
            overspent = before.overspends(after: { $0 = after }, now: .now)
            return result
        }
        if overspent, case .ready(let ledger) = status {
            Notifier.overspent(balance: ledger.summary(now: now).balance)
        }
        return result
    }

    /// For payments changed on the screen: a failure is shown there. Returns
    /// whether the change was made and saved.
    @discardableResult
    func changePayments(_ change: (inout Ledger) -> Bool) -> Bool {
        do {
            return try updatePayments(change)
        } catch {
            saveFailed = true
            return false
        }
    }

    /// For changes made on the screen: a failure is shown there. Returns whether it was saved.
    @discardableResult
    func change(_ change: (inout Ledger) -> Void) -> Bool {
        do {
            try update(change)
            return true
        } catch {
            saveFailed = true
            return false
        }
    }

    private func save(_ ledger: Ledger) {
        do {
            try file.save(ledger)
            status = .ready(ledger)
            now = .now
        } catch {
            saveFailed = true
        }
    }
}
