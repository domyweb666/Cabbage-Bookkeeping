import CloudKit
import FinanceCore
import Foundation

/// 跟 iCloud 說話的地方。一本共用帳本是主人 iCloud 裡的一個資料區，裡面每一樣東西一筆 record。
/// 自己開的在自己的資料庫（own），加入別人的在共用資料庫（joined），各一個 CKSyncEngine。
/// 沒設好 iCloud 權限時建 CKContainer 會讓 App 關掉，所以只有 SharedLedgers.isCloudReady 才會建這個。
@MainActor
final class SharedCloud: CKSyncEngineDelegate {
    nonisolated static let containerID = "iCloud.org.domyweb.baicai"
    private nonisolated static let recordType = "Item"
    private nonisolated static let zonePrefix = "ledger-"
    /// 一次送幾筆。iCloud 的上限是 250。
    private nonisolated static let batchSize = 200

    private enum Field {
        static let kind = "kind"
        static let editedAt = "editedAt"
        static let payload = "payload"
    }

    private let container = CKContainer(identifier: containerID)
    private unowned let host: SharedLedgers
    private var own: CKSyncEngine?
    private var joined: CKSyncEngine?

    /// syncsOwn 是 false：主人的訂閱到期，或還沒問到。自己開的先不連，加入別人的照常。
    init(host: SharedLedgers, syncsOwn: Bool) {
        self.host = host
        if syncsOwn { startOwn() }
        joined = CKSyncEngine(CKSyncEngine.Configuration(
            database: container.sharedCloudDatabase,
            stateSerialization: Self.position(host.saved.joinedEngine), delegate: self
        ))
    }

    /// 開始同步自己開的那幾本，從上次抓到的地方接下去。本來就開著回傳 false。
    @discardableResult
    func startOwn() -> Bool {
        guard own == nil else { return false }
        own = CKSyncEngine(CKSyncEngine.Configuration(
            database: container.privateCloudDatabase,
            stateSerialization: Self.position(host.saved.ownEngine), delegate: self
        ))
        return true
    }

    /// 停掉自己開的那幾本。還沒送的留在 SharedLedgerState.pending，接上時再排。
    func stopOwn() {
        guard let engine = own else { return }
        own = nil
        Task { await engine.cancelOperations() }
    }

    private nonisolated static func position(_ data: Data?) -> CKSyncEngine.State.Serialization? {
        data.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
    }

    private nonisolated static func zone(_ ledger: UUID, owner: String) -> CKRecordZone.ID {
        CKRecordZone.ID(zoneName: zonePrefix + ledger.uuidString, ownerName: owner)
    }

    private nonisolated static func ledger(_ zone: CKRecordZone.ID) -> UUID? {
        guard zone.zoneName.hasPrefix(zonePrefix) else { return nil }
        return UUID(uuidString: String(zone.zoneName.dropFirst(zonePrefix.count)))
    }

    private func engine(isOwner: Bool) -> CKSyncEngine? { isOwner ? own : joined }

    // MARK: - 送

    func send(_ state: SharedLedgerState, keys: [String], ledger: UUID) {
        guard !keys.isEmpty, let engine = engine(isOwner: state.isOwner) else { return }
        let zone = Self.zone(ledger, owner: state.zoneOwner)
        engine.state.add(pendingRecordZoneChanges: keys.map {
            .saveRecord(CKRecord.ID(recordName: $0, zoneID: zone))
        })
    }

    /// 主人刪掉整個資料區；成員把它從自己這邊拿掉，等於離開。
    func remove(_ ledger: UUID, _ place: SharedInfo.Place) {
        let zone = Self.zone(ledger, owner: place.zoneOwner)
        if let engine = engine(isOwner: place.isOwner) {
            engine.state.add(pendingDatabaseChanges: [.deleteZone(zone)])
        } else if place.isOwner {
            Task { await deleteOwn(zone, ledger) }
        }
    }

    /// 訂閱到期、同步停著的時候，主人還是可以不再一起記、刪掉帳本，直接跟 iCloud 說。
    /// 沒說成的留在 saved.leaving，下次打開再說。
    private func deleteOwn(_ zone: CKRecordZone.ID, _ ledger: UUID) async {
        guard host.saved.leaving[ledger] != nil else { return }
        do {
            _ = try await container.privateCloudDatabase.deleteRecordZone(withID: zone)
            host.left(ledger)
        } catch let error as CKError where [.zoneNotFound, .userDeletedZone].contains(error.code) {
            host.left(ledger)
        } catch {
            // 連不上，留著下次再說。
        }
    }

    func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        // 停掉的那個不再送，還沒送的都留著。
        guard syncEngine === own || syncEngine === joined else { return nil }
        let scope = context.options.scope
        var records: [CKRecord] = []
        var stale: [CKSyncEngine.PendingRecordZoneChange] = []
        for change in syncEngine.state.pendingRecordZoneChanges where scope.contains(change) {
            guard records.count < Self.batchSize else { break }
            if case .saveRecord(let id) = change, let record = record(for: id) {
                records.append(record)
            } else {
                stale.append(change)
            }
        }
        if !stale.isEmpty { syncEngine.state.remove(pendingRecordZoneChanges: stale) }
        guard !records.isEmpty else { return nil }
        return CKSyncEngine.RecordZoneChangeBatch(recordsToSave: records, recordIDsToDelete: [], atomicByZone: false)
    }

    private func record(for id: CKRecord.ID) -> CKRecord? {
        guard let ledger = Self.ledger(id.zoneID), let state = host.states[ledger],
              let waiting = state.pending[id.recordName], let payload = try? JSONEncoder().encode(waiting) else { return nil }
        let record = state.base[id.recordName]?.tag.flatMap(Self.restore)
            ?? CKRecord(recordType: Self.recordType, recordID: id)
        record[Field.kind] = String(id.recordName.prefix { $0 != "-" })
        record[Field.editedAt] = waiting.editedAt
        record[Field.payload] = payload
        return record
    }

    // MARK: - 收

    func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        // 停掉之後才到的回應不收：進度也沒往前記，接上時會再抓一次、再送一次。
        guard syncEngine === own || syncEngine === joined else { return }
        let isOwn = syncEngine === own
        switch event {
        case .stateUpdate(let update):
            host.keepEngine(try? JSONEncoder().encode(update.stateSerialization), isOwn: isOwn)
        case .accountChange(let change):
            accountChanged(change)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions {
                if let ledger = Self.ledger(deletion.zoneID) { host.zoneGone(ledger, isOwner: isOwn) }
            }
        case .fetchedRecordZoneChanges(let changes):
            fetched(changes.modifications.map(\.record), isOwn: isOwn)
        case .didFetchRecordZoneChanges(let done):
            // 正在加入的那本由 accept 自己抓整本，抓完才算數。
            if done.error == nil, let ledger = Self.ledger(done.zoneID), ledger != host.joining { host.finish(ledger) }
        case .sentDatabaseChanges(let sent):
            for zone in sent.deletedZoneIDs {
                if let ledger = Self.ledger(zone) { host.left(ledger) }
            }
            // 本來就沒有了也算離開成了。其他的下次打開再送。
            for (zone, error) in sent.failedZoneDeletes where [.zoneNotFound, .userDeletedZone].contains(error.code) {
                if let ledger = Self.ledger(zone) { host.left(ledger) }
            }
        case .sentRecordZoneChanges(let sent):
            for record in sent.savedRecords {
                if let ledger = Self.ledger(record.recordID.zoneID), let entry = Self.entry(record) {
                    host.sent(entry, ledger: ledger)
                }
            }
            for failure in sent.failedRecordSaves { failed(failure.record, failure.error, isOwn: isOwn) }
        default:
            break
        }
    }

    private func accountChanged(_ change: CKSyncEngine.Event.AccountChange) {
        switch change.changeType {
        case .signIn(let user): host.signedIn(user.recordName)
        case .switchAccounts(_, let user): host.signedIn(user.recordName)
        // 登出先停著，手機上的帳不動。再登入時才看是不是同一個人。
        case .signOut: break
        @unknown default: break
        }
    }

    private func fetched(_ records: [CKRecord], isOwn: Bool) {
        for (zone, list) in Dictionary(grouping: records, by: \.recordID.zoneID) {
            guard let ledger = Self.ledger(zone) else { continue }
            let entries = list.compactMap(Self.entry)
            if !entries.isEmpty {
                host.received(entries, ledger: ledger, isOwner: isOwn, zoneOwner: zone.ownerName)
            }
            for case let share as CKShare in list { host.setMembers(Self.members(of: share), ledger: ledger) }
        }
    }

    private func failed(_ record: CKRecord, _ error: CKError, isOwn: Bool) {
        let zone = record.recordID.zoneID
        guard let ledger = Self.ledger(zone) else { return }
        switch error.code {
        case .serverRecordChanged:
            // 別人先改了：合起來，還有自己的改動就會再送一次。
            if let server = error.serverRecord, let entry = Self.entry(server) {
                host.received([entry], ledger: ledger, isOwner: isOwn, zoneOwner: zone.ownerName)
            }
        // 自己那邊的資料區不見了（另一支手機停掉了）：當成不再一起記，手機上的帳留著。
        case .zoneNotFound where isOwn, .userDeletedZone where isOwn:
            host.zoneGone(ledger, isOwner: true)
        case .unknownItem:
            host.resend(record.recordID.recordName, ledger: ledger)
        case .quotaExceeded:
            host.outOfSpace(ledger)
        // 沒網路、忙線這些 CKSyncEngine 自己會再試。其他的留在待送清單，下次打開再送。
        default:
            break
        }
    }

    // MARK: - 邀請

    func prepareInvite(_ ledger: Ledger, state: SharedLedgerState?) async -> SharedInvite.Sheet? {
        guard (try? await container.accountStatus()) == .available else {
            host.problem = Words.Shared.noAccount
            return nil
        }
        do {
            let isOwner = state?.isOwner ?? true
            let database = isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase
            let zone = Self.zone(ledger.id, owner: state?.zoneOwner ?? CKCurrentUserDefaultName)
            if state == nil {
                own?.state.remove(pendingDatabaseChanges: [.deleteZone(zone)])
                _ = try await database.save(CKRecordZone(zoneID: zone))
                host.began(ledger.id, zoneOwner: zone.ownerName)
            }
            let share = try await share(in: zone, of: database, title: ledger.name)
            host.setMembers(Self.members(of: share), ledger: ledger.id)
            return SharedInvite.Sheet(ledger: ledger, share: share, container: container)
        } catch {
            host.problem = Words.Shared.failedInvite
            return nil
        }
    }

    private func share(in zone: CKRecordZone.ID, of database: CKDatabase, title: String) async throws -> CKShare {
        let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zone)
        do {
            if let found = try await database.record(for: id) as? CKShare { return found }
        } catch let error as CKError where error.code == .unknownItem {
            // 還沒邀請過，往下開一份新的。
        }
        let share = CKShare(recordZoneID: zone)
        share[CKShare.SystemFieldKey.title] = title
        // 只有被邀請的人能加入，拿到連結的陌生人進不來。
        share.publicPermission = .none
        return try await database.save(share) as? CKShare ?? share
    }

    func sharingChanged(_ share: CKShare) {
        if let ledger = Self.ledger(share.recordID.zoneID) { host.setMembers(Self.members(of: share), ledger: ledger) }
    }

    func accept(_ metadata: CKShare.Metadata) async {
        let zone = metadata.share.recordID.zoneID
        guard metadata.containerIdentifier == Self.containerID, let ledger = Self.ledger(zone),
              ledger != Ledger.mainID, metadata.participantRole != .owner else { return }
        // 剛離開又加入：還沒送出去的「離開」要拿掉，不然會把自己踢出去。
        joined?.state.remove(pendingDatabaseChanges: [.deleteZone(zone)])
        do {
            let share = try await container.accept(metadata)
            guard host.beginJoining(ledger, zoneOwner: zone.ownerName) else { return }
            try await fetchWhole(zone)
            host.finish(ledger)
            host.setMembers(Self.members(of: share), ledger: ledger)
        } catch {
            host.failedJoining()
        }
    }

    /// 整本自己抓一次。CKSyncEngine 只抓它沒看過的，離開過再加入時會漏。
    private func fetchWhole(_ zone: CKRecordZone.ID) async throws {
        var token: CKServerChangeToken?
        var hasMore = true
        while hasMore {
            let page = try await container.sharedCloudDatabase.recordZoneChanges(inZoneWith: zone, since: token)
            fetched(try page.modificationResultsByID.values.map { try $0.get().record }, isOwn: false)
            token = page.changeToken
            hasMore = page.moreComing
        }
    }

    // MARK: - 換算

    private nonisolated static func entry(_ record: CKRecord) -> SharedEntry? {
        guard record.recordType == recordType, let data = record[Field.payload] as? Data,
              let payload = try? JSONDecoder().decode(SharedPayload.self, from: data),
              payload.item.key == record.recordID.recordName else { return nil }
        let creator = record.creatorUserRecordID?.recordName
        // 有人手機的時間調快了，不能讓他的改動永遠贏：最晚只算到 iCloud 收到的那一刻。
        let editedAt = min(payload.editedAt, record.modificationDate ?? payload.editedAt)
        return SharedEntry(
            item: payload.item, editedAt: editedAt,
            author: creator == CKCurrentUserDefaultName ? nil : creator, tag: keep(record),
            savedAt: record.modificationDate
        )
    }

    private nonisolated static func keep(_ record: CKRecord) -> Data {
        let archiver = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: archiver)
        archiver.finishEncoding()
        return archiver.encodedData
    }

    private nonisolated static func restore(_ data: Data) -> CKRecord? {
        guard let reader = try? NSKeyedUnarchiver(forReadingFrom: data) else { return nil }
        reader.requiresSecureCoding = true
        defer { reader.finishDecoding() }
        return CKRecord(coder: reader)
    }

    private nonisolated static func members(of share: CKShare) -> [SharedMember] {
        let me = share.currentUserParticipant
        return share.participants.compactMap { person in
            guard person.acceptanceStatus != .removed else { return nil }
            let user = person.userIdentity
            let name = user.nameComponents.map { PersonNameComponentsFormatter().string(from: $0) } ?? ""
            let contact = user.lookupInfo?.emailAddress ?? user.lookupInfo?.phoneNumber
            return SharedMember(
                id: user.userRecordID?.recordName ?? contact ?? "", name: name, isMe: person == me,
                isOwner: person.role == .owner, hasJoined: person.acceptanceStatus == .accepted
            )
        }
    }
}
