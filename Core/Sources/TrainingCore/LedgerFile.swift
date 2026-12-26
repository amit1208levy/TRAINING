import Foundation

/// Keeps the ledger in one file on the device.
public struct LedgerFile: Sendable {
    public enum Problem: Error, Equatable, Sendable {
        /// The file is there, but it can't be opened or understood.
        case unreadable
        case notSaved
    }

    private struct Contents: Codable {
        static let currentVersion = 1
        let version: Int
        let ledger: Ledger
    }

    private let url: URL

    public init(in folder: URL) { url = folder.appendingPathComponent("ledger.json") }

    /// Nil when nothing was saved yet. A file that can't be read is an error,
    /// so it is never taken for a first use and replaced.
    public func load() throws -> Ledger? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        guard let data = try? Data(contentsOf: url),
              let contents = try? JSONDecoder().decode(Contents.self, from: data),
              contents.version == Contents.currentVersion else { throw Problem.unreadable }
        return contents.ledger
    }

    public func save(_ ledger: Ledger) throws {
        // Payments are recorded while the phone is locked, so the file has to
        // be open from the first unlock after the phone was turned on.
        #if os(iOS)
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        #else
        let options: Data.WritingOptions = .atomic
        #endif
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(Contents(version: Contents.currentVersion, ledger: ledger)).write(to: url, options: options)
        } catch {
            throw Problem.notSaved
        }
    }

    /// Makes room for a new ledger. The old file stays on the device under another name.
    public func setAside() throws {
        let name = "ledger-\(UUID().uuidString).json"
        do {
            try FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent(name))
        } catch {
            throw Problem.notSaved
        }
    }
}
