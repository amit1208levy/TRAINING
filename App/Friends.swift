import CloudKit
import Foundation
import Observation
import TrainingCore

/// The group of friends, kept in iCloud. The one who makes the group owns a
/// zone in their iCloud and shares it with a link; everyone in it, the owner
/// too, keeps one record there with what they share (`SharedProgress`).
///
/// Only workouts, goals and the streak are written to iCloud. The boards and
/// the feed are worked out on each phone (`FriendsGroup`).
@MainActor @Observable
final class Friends {
    enum Status: Equatable {
        /// Not looked at yet.
        case unknown
        case loading
        /// No iCloud account on this iPhone, or iCloud is off for the app.
        case noAccount
        case noGroup
        case group(FriendsGroup)
        /// The one who made the group closed it, or this phone was taken out of it.
        case closed
        /// iCloud could not be reached, and there is nothing to show yet.
        case failed
    }

    /// Where the group is kept. The zone of the one who made it.
    private struct Place: Codable, Equatable {
        let zoneName: String
        let ownerName: String
        let isOwner: Bool

        var zoneID: CKRecordZone.ID { CKRecordZone.ID(zoneName: zoneName, ownerName: ownerName) }
    }

    static let shared = Friends()
    /// Also in Config/TrainingApp.entitlements.
    static let containerID = "iCloud.com.amitlevy.training"
    private static let memberType = "Member"
    private static let progressKey = "progress"
    /// A member's record is a few kilobytes. Anything much larger was not written by the app.
    private static let largestProgress = 200_000

    private(set) var status = Status.unknown
    /// The link that brings friends into the group.
    private(set) var inviteURL: URL?
    private(set) var isWorking = false
    /// The last attempt to reach iCloud failed, while an earlier group is still shown.
    private(set) var syncFailed = false
    /// A link to a group that was opened before a name was chosen.
    private(set) var pendingInvite: CKShare.Metadata?
    /// Goes up every time a link to a group is opened, so the screen can move to the friends.
    private(set) var invitesOpened = 0

    /// The name the group sees.
    var name: String {
        didSet { UserDefaults.standard.set(name, forKey: Self.nameKey) }
    }

    private static let nameKey = "friends.name"
    private static let placeKey = "friends.place"
    @ObservationIgnored private var myRecordName: String?

    private var place: Place? {
        didSet {
            let data = place.flatMap { try? JSONEncoder().encode($0) }
            UserDefaults.standard.set(data, forKey: Self.placeKey)
        }
    }

    var isOwner: Bool { place?.isOwner == true }
    var hasName: Bool { SharedProgress.clean(name: name) != nil }

    private init() {
        name = UserDefaults.standard.string(forKey: Self.nameKey) ?? ""
        place = UserDefaults.standard.data(forKey: Self.placeKey).flatMap { try? JSONDecoder().decode(Place.self, from: $0) }
    }

    /// The container is opened only when it is needed: builds for testing in
    /// the simulator have no iCloud.
    private static var container: CKContainer { CKContainer(identifier: containerID) }

    private func database(for place: Place) -> CKDatabase {
        place.isOwner ? Self.container.privateCloudDatabase : Self.container.sharedCloudDatabase
    }

    // MARK: Keeping in step

    /// Shares this phone's progress and reads everyone's. Called when the
    /// friends are shown and after every change to the ledger.
    func sync(_ ledger: Ledger, now: Date) async {
        #if DEBUG
        if SampleData.isOffline {
            status = SampleData.friends(now: now).map { .group($0) } ?? .noGroup
            inviteURL = SampleData.friends(now: now) == nil ? nil : URL(string: "https://www.icloud.com/share/sample")
            return
        }
        #endif
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        if case .group = status {} else { status = .loading }
        do {
            guard try await Self.container.accountStatus() == .available else {
                status = .noAccount
                return
            }
            guard let place else {
                status = .noGroup
                return
            }
            let me = try await recordName()
            if let progress = ledger.sharedProgress(name: name, now: now) {
                try await save(progress, as: me, in: place)
            }
            let group = try await readGroup(in: place, me: me, weeks: ledger.weeks)
            guard self.place == place else { return }
            status = .group(group)
            syncFailed = false
            if inviteURL == nil { inviteURL = try? await share(in: place)?.url }
        } catch {
            failed(error)
        }
    }

    // MARK: Making, joining and leaving

    /// Makes a new group owned by this phone. Returns whether it was made.
    @discardableResult
    func makeGroup(_ ledger: Ledger, now: Date) async -> Bool {
        guard hasName, !isWorking else { return false }
        isWorking = true
        do {
            let zone = CKRecordZone(zoneName: "friends-\(UUID().uuidString)")
            let database = Self.container.privateCloudDatabase
            _ = try await database.modifyRecordZones(saving: [zone], deleting: [])
            let share = CKShare(recordZoneID: zone.zoneID)
            share[CKShare.SystemFieldKey.title] = "קבוצת אימונים" as CKRecordValue
            // Anyone with the link can join, and write their own progress.
            share.publicPermission = .readWrite
            let (saved, _) = try await database.modifyRecords(saving: [share], deleting: [])
            for result in saved.values { _ = try result.get() }
            place = Place(zoneName: zone.zoneID.zoneName, ownerName: zone.zoneID.ownerName, isOwner: true)
            inviteURL = share.url
            isWorking = false
            await sync(ledger, now: now)
            return true
        } catch {
            isWorking = false
            failed(error)
            return false
        }
    }

    /// A link to a group was opened. Without a name, the screen asks for one first.
    func open(_ invite: CKShare.Metadata) {
        invitesOpened += 1
        // The one who made the group opened their own link.
        if invite.participantRole == .owner { return }
        pendingInvite = invite
    }

    func dropInvite() { pendingInvite = nil }

    /// Joins the group of the link that was opened. Only one group at a time,
    /// so the last one is left first.
    func join(_ ledger: Ledger, now: Date) async {
        guard let invite = pendingInvite, hasName, !isWorking else { return }
        if place != nil { await leave() }
        isWorking = true
        do {
            _ = try await Self.container.accept(invite)
            let zoneID = invite.share.recordID.zoneID
            place = Place(zoneName: zoneID.zoneName, ownerName: zoneID.ownerName, isOwner: false)
            pendingInvite = nil
            inviteURL = invite.share.url
            isWorking = false
            await sync(ledger, now: now)
        } catch {
            isWorking = false
            failed(error)
        }
    }

    /// Takes this phone out of the group, with what it shared. The one who made
    /// the group closes it for everyone.
    func leave() async {
        guard let place, !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            let database = database(for: place)
            if !place.isOwner, let me = myRecordName {
                _ = try? await database.modifyRecords(saving: [], deleting: [CKRecord.ID(recordName: me, zoneID: place.zoneID)])
            }
            // Deleting a zone shared with this phone leaves the group without touching it.
            _ = try await database.modifyRecordZones(saving: [], deleting: [place.zoneID])
            forget()
        } catch let error where Self.groupIsGone(error) {
            forget()
        } catch {
            syncFailed = true
        }
    }

    private func forget() {
        place = nil
        inviteURL = nil
        status = .noGroup
        syncFailed = false
    }

    // MARK: Records

    private func recordName() async throws -> String {
        if let myRecordName { return myRecordName }
        let name = try await Self.container.userRecordID().recordName
        myRecordName = name
        return name
    }

    private func save(_ progress: SharedProgress, as me: String, in place: Place) async throws {
        let record = CKRecord(recordType: Self.memberType, recordID: CKRecord.ID(recordName: me, zoneID: place.zoneID))
        record[Self.progressKey] = try progress.encoded() as CKRecordValue
        let (saved, _) = try await database(for: place).modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys)
        for result in saved.values { _ = try result.get() }
    }

    private func readGroup(in place: Place, me: String, weeks: WeekCalendar) async throws -> FriendsGroup {
        let database = database(for: place)
        var records: [CKRecord] = []
        var token: CKServerChangeToken?
        var more = true
        while more {
            let changes = try await database.recordZoneChanges(inZoneWith: place.zoneID, since: token)
            records += changes.modificationResultsByID.values.compactMap { try? $0.get().record }
            token = changes.changeToken
            more = changes.moreComing
        }
        let members = records.filter { $0.recordType == Self.memberType }.compactMap { record -> Member? in
            guard let data = record[Self.progressKey] as? Data, data.count <= Self.largestProgress,
                  let progress = SharedProgress.decoded(from: data) else { return nil }
            let id = record.recordID.recordName
            return Member(id: id, progress: progress, isMe: id == me)
        }
        return FriendsGroup(members: members, weeks: weeks)
    }

    private func share(in place: Place) async throws -> CKShare? {
        let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: place.zoneID)
        return try await database(for: place).record(for: id) as? CKShare
    }

    // MARK: Problems

    private func failed(_ error: Error) {
        let codes = Self.codes(of: error)
        if codes.contains(.notAuthenticated) {
            status = .noAccount
        } else if Self.groupIsGone(error) {
            forget()
            status = .closed
        } else if case .group = status {
            syncFailed = true
        } else {
            status = .failed
        }
    }

    private static func groupIsGone(_ error: Error) -> Bool {
        !codes(of: error).isDisjoint(with: [.zoneNotFound, .userDeletedZone, .unknownItem, .participantMayNeedVerification])
    }

    /// The codes of an error and of the errors inside it.
    private static func codes(of error: Error) -> Set<CKError.Code> {
        guard let error = error as? CKError else { return [] }
        var codes: Set<CKError.Code> = [error.code]
        for inner in (error.partialErrorsByItemID ?? [:]).values {
            if let inner = inner as? CKError { codes.insert(inner.code) }
        }
        return codes
    }
}
