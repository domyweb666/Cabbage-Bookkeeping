import FinanceCore
import Foundation
import Observation

/// 共用帳本的中心：哪幾本是共用的、和誰、哪一筆誰記的，以及手機和 iCloud 中間的轉接。
/// 合併的規則在 FinanceCore/SharedLedgerState.swift；真的碰 iCloud 的在 SharedCloud.swift。
/// 沒開放、或沒有共用的帳本時，這裡什麼都不做，也不碰 iCloud。
@MainActor
@Observable
final class SharedLedgers {
    static let shared = SharedLedgers()

    /// 這一版有沒有開放（project.yml 的 BaicaiCloudSharing）。後台沒設好之前是關的，畫面上看不到。
    nonisolated static let isOffered = isCloudReady || AppConfig.current.sharedDemo
    nonisolated static let isCloudReady = !AppConfig.current.inMemory
        && Bundle.main.object(forInfoDictionaryKey: "BaicaiCloudSharing") as? Bool == true

    private(set) var states: [UUID: SharedLedgerState] = [:]
    /// 別人記的那幾筆：紀錄 → 記的人。
    private(set) var authors: [UUID: String] = [:]
    /// 剛按了邀請連結、正在下載的那一本。
    private(set) var joining: UUID?
    /// 主人的 iCloud 滿了、改動送不出去的那幾本。
    private(set) var full: Set<UUID> = []
    /// 分帳按過的結清，每一本的都在，收回的也在。
    private(set) var settled: [SplitSettlement] = []
    var problem: String?

    @ObservationIgnored private(set) var saved = SharedInfo()
    /// 有收到的沒寫成。這次開 app 不再往前記 iCloud 抓到哪裡，下次從頭抓。
    @ObservationIgnored private var mustRefetch = false
    @ObservationIgnored private weak var model: LedgerModel?
    @ObservationIgnored private var cloud: SharedCloud?
    @ObservationIgnored private var flushing: Task<Void, Never>?

    // MARK: - 開始

    func start(_ model: LedgerModel) {
        guard Self.isOffered else { return }
        self.model = model
        if AppConfig.current.sharedDemo {
            startDemo(model)
        } else {
            guard !model.loadFailed, let read = try? model.store.sharedProgress() else { return }
            saved = read.info
            settled = read.info.settlements ?? []
            states = Dictionary(read.states.map { ($0.ledgerId, $0) }, uniquingKeysWith: { first, _ in first })
            // 換了版本就從頭抓一次：新版才看得懂的資料，舊版收到時跳過了。
            let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
            if saved.build != build {
                saved.build = build
                saved.ownEngine = nil
                saved.joinedEngine = nil
            }
            refreshAuthors()
            // 上次關掉前還沒記到的改動，不知道什麼時候改的。
            for id in Array(states.keys) { notice(id, now: nil) }
            // 上次收到的沒寫成，重新比一次。
            for (id, state) in states where !state.isReady && state.isWhole { finish(id) }
        }
        model.onChange = { [weak self] in self?.noticeSoon() }
        markOwnerFull()
        if !states.isEmpty || !saved.leaving.isEmpty || SharedInvite.waiting != nil { connect() }
        if let invite = SharedInvite.waiting {
            SharedInvite.waiting = nil
            Task { await cloud?.accept(invite) }
        }
    }

    /// 開始跟 iCloud 同步。用到才開：沒共用的人不會碰到 iCloud。
    func connect() {
        guard Self.isCloudReady, cloud == nil, model?.loadFailed == false else { return }
        cloud = SharedCloud(host: self)
        sendEverything()
    }

    /// 還沒送的、還沒跟 iCloud 說成的離開，全部再排一次。重複排沒關係。
    private func sendEverything() {
        for (id, state) in states where state.isReady { cloud?.send(state, keys: Array(state.pending.keys), ledger: id) }
        for (id, place) in saved.leaving { cloud?.remove(id, place) }
    }

    func open(_ invite: SharedInvite.Metadata) {
        guard model != nil else {
            SharedInvite.waiting = invite
            return
        }
        connect()
        Task { await cloud?.accept(invite) }
    }

    // MARK: - 給畫面用的

    func isShared(_ ledger: UUID) -> Bool { states[ledger] != nil }
    func isOwner(_ ledger: UUID) -> Bool { states[ledger]?.isOwner ?? true }
    func members(_ ledger: UUID) -> [SharedMember] { states[ledger]?.members ?? [] }

    private func others(_ ledger: UUID) -> [SharedMember] { members(ledger).filter { !$0.isMe && $0.hasJoined } }

    /// 帳本那一列的第三行：「和小美一起記」。還沒有人加入就不寫。
    func companions(_ ledger: UUID) -> String? {
        let names = others(ledger).map(Self.name)
        return names.isEmpty ? nil : Words.Shared.with(names)
    }

    /// 送不出去要說的。沒事是 nil。
    func trouble(_ ledger: UUID) -> String? {
        guard full.contains(ledger) else { return nil }
        return isOwner(ledger) ? Words.Shared.fullMine : Words.Shared.fullOther
    }

    /// 別人記的才有名字。
    func writer(of row: Txn) -> String? {
        guard isShared(row.ledgerKey), let author = authors[row.id] else { return nil }
        return members(row.ledgerKey).first { $0.id == author }.map(Self.name) ?? Words.Shared.someone
    }

    nonisolated static func name(_ member: SharedMember) -> String {
        member.name.isEmpty ? Words.Shared.someone : member.name
    }

    /// 刪這本之前要說的。沒共用是 nil，用一般那句。
    func deleteMessage(_ ledger: UUID) -> String? {
        guard isShared(ledger) else { return nil }
        guard isOwner(ledger) else { return Words.Shared.leaveMessage }
        let count = others(ledger).count
        return count > 0 ? Words.Shared.deleteOwned(count) : nil
    }

    /// 清除所有資料前多說的。沒有共用是空的。
    var eraseWarning: String {
        let owned = states.values.filter(\.isOwner).map(\.ledgerId)
        let people = owned.reduce(0) { $0 + others($1).count }
        var text = ""
        if people > 0 { text += Words.Shared.eraseOwned(people) }
        if states.count > owned.count { text += Words.Shared.eraseJoined }
        return text
    }

    // MARK: - 動作

    /// 準備好可以邀請的東西，交給系統的邀請畫面。沒登入 iCloud、連不上會寫在 problem。
    func prepareInvite(_ ledger: Ledger) async -> SharedInvite.Sheet? {
        guard !ledger.isMain else { return nil }
        connect()
        guard let cloud else {
            problem = Words.Shared.noAccount
            return nil
        }
        return await cloud.prepareInvite(ledger, state: states[ledger.id])
    }

    func sharingChanged(_ share: SharedInvite.Share) { cloud?.sharingChanged(share) }

    /// 資料區開好了，這本從現在起是共用的，整本送上去。
    func began(_ ledger: UUID, zoneOwner: String) {
        guard states[ledger] == nil else { return }
        saved.leaving[ledger] = nil
        states[ledger] = SharedLedgerState(ledgerId: ledger, isOwner: true, zoneOwner: zoneOwner, isReady: true)
        flush()
    }

    /// 刪一本。共用的：主人刪掉大家的都會消失，成員刪掉等於離開。
    func delete(_ ledger: Ledger) {
        guard isShared(ledger.id) else {
            _ = model?.deleteLedger(ledger)
            return
        }
        if isOwner(ledger.id) {
            if model?.deleteLedger(ledger) == true { forget(ledger.id, tellCloud: true) }
        } else {
            leave(ledger.id)
        }
    }

    /// 主人：不再一起記，自己手機上的留著。成員：離開，手機上的拿掉。
    func leave(_ ledger: UUID) {
        guard let state = states[ledger] else { return }
        forget(ledger, tellCloud: true)
        if !state.isOwner { _ = model?.dropLedger(ledger) }
    }

    /// 清除所有資料之後叫。
    func leaveAll() {
        for ledger in Array(states.keys) { forget(ledger, tellCloud: true) }
        // 帳都清空了，誰記的也不用留。
        saved.pastAuthors = [:]
        settled = []
        refreshAuthors()
        save()
    }

    /// 這本從現在起不是共用的。馬上存，app 下一秒被關掉也記得還要跟 iCloud 說。
    private func forget(_ ledger: UUID, tellCloud: Bool) {
        if tellCloud { connect() }
        guard let state = states.removeValue(forKey: ledger) else { return }
        // 帳留在手機上的話，別人記的還是別人記的，不能突然算進自己的成就。
        if state.isOwner { saved.pastAuthors.merge(state.otherAuthors) { _, new in new } }
        // 帳還留在手機上的話結清紀錄也留著，之後再開共用會接著算；帳不在了才拿掉。
        if !state.isOwner || model?.hasLedger(ledger) != true { settled.removeAll { $0.ledgerId == ledger } }
        if tellCloud, Self.isCloudReady {
            let place = SharedInfo.Place(isOwner: state.isOwner, zoneOwner: state.zoneOwner)
            saved.leaving[ledger] = place
            cloud?.remove(ledger, place)
        }
        full.remove(ledger)
        refreshAuthors()
        save(forgetting: [ledger])
    }

    // MARK: - 手機 → iCloud

    /// 連著改好幾筆只比一次。
    private func noticeSoon() {
        guard !states.isEmpty else { return }
        flushing?.cancel()
        flushing = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    private func flush() {
        markOwnerFull()
        for id in Array(states.keys) { notice(id, now: Date()) }
    }

    /// 自己開的那幾本寫上「我買了完整版沒」，一起記的人靠它進分帳。還沒問到 Apple 就先不動，留著上次寫的。
    /// 別人把這一欄改掉送回來，下一輪也是在這裡寫回去。
    private func markOwnerFull() {
        let status = FullVersion.shared.status
        guard status != .unknown, let model else { return }
        let owned = states.values.filter { $0.isOwner && $0.isReady }.map(\.ledgerId)
        guard !owned.isEmpty else { return }
        model.markOwnerFull(FullAccess.isUnlocked(status), ledgers: owned)
    }

    /// 買了、退款了（FullVersion 叫）：自己開的共用帳本要跟著改，送給一起記的人。
    func fullVersionChanged() {
        guard model != nil, !states.isEmpty else { return }
        flush()
    }

    private func notice(_ ledger: UUID, now: Date?) {
        guard let model, !model.loadFailed, var state = states[ledger], state.isReady else { return }
        let keys = state.notice(model.sharedItems(of: ledger) + settledItems(ledger), now: now)
        guard !state.touched.isEmpty else { return }
        states[ledger] = state
        save()
        cloud?.send(state, keys: keys, ledger: ledger)
    }

    // MARK: - iCloud → 手機

    /// 收到一批。沒看過的那本（重裝過、同一個帳號的另一支手機）先建一份，等整本下載完再放進來。
    func received(_ entries: [SharedEntry], ledger: UUID, isOwner: Bool, zoneOwner: String) {
        guard ledger != Ledger.mainID, saved.leaving[ledger] == nil, let model else { return }
        // 先把手機上還沒發現的改動記下來，才知道兩邊是不是都改了。
        notice(ledger, now: Date())
        var state = states[ledger]
            ?? SharedLedgerState(ledgerId: ledger, isOwner: isOwner, zoneOwner: zoneOwner, isReady: false)
        var writes: [String: SharedItem] = [:]
        for entry in entries {
            if let item = state.receive(entry) { writes[item.key] = item }
        }
        states[ledger] = state
        write(Array(writes.values), ledger, model)
        if let now = states[ledger], now.isReady { cloud?.send(now, keys: Array(now.pending.keys), ledger: ledger) }
        refreshAuthors()
    }

    /// 這本下載完了。
    func finish(_ ledger: UUID) {
        guard let model, var state = states[ledger], !state.isReady,
              state.base["ledger-" + ledger.uuidString] != nil else { return }
        let writes = state.finishFirstFetch(local: model.sharedItems(of: ledger) + settledItems(ledger))
        states[ledger] = state
        write(writes, ledger, model)
        refreshAuthors()
        if let now = states[ledger], now.isReady {
            cloud?.send(now, keys: Array(now.pending.keys), ledger: ledger)
            if joining == ledger {
                joining = nil
                model.switchLedger(to: ledger)
                model.notice(Words.Shared.joined(model.currentLedger.name))
            }
        }
    }

    private func write(_ items: [SharedItem], _ ledger: UUID, _ model: LedgerModel) {
        // 結清紀錄不放在帳的那幾張表，跟同步進度存在一起，下面一次存。
        for case .settlement(let record) in items { put(record) }
        if model.takeShared(items, ledger: ledger, progress: progress()) {
            markSaved()
            return
        }
        // 沒寫進手機：先停下來，下次打開從頭抓、重新比，不能當成收過了。
        states[ledger]?.restart()
        mustRefetch = true
        saved.ownEngine = nil
        saved.joinedEngine = nil
    }

    func sent(_ entry: SharedEntry, ledger: UUID) {
        guard var state = states[ledger] else { return }
        let again = state.sent(entry.item.key, entry)
        states[ledger] = state
        full.remove(ledger)
        if again { cloud?.send(state, keys: [entry.item.key], ledger: ledger) }
        save()
    }

    func outOfSpace(_ ledger: UUID) { full.insert(ledger) }

    /// 雲端找不到這一份，當成新的再送。
    func resend(_ key: String, ledger: UUID) {
        states[ledger]?.forgetTag(key)
        if let state = states[ledger] { cloud?.send(state, keys: [key], ledger: ledger) }
    }

    func setMembers(_ members: [SharedMember], ledger: UUID) {
        guard states[ledger] != nil, states[ledger]?.members != members else { return }
        states[ledger]?.members = members
        save()
    }

    /// 雲端上那本沒了：主人停掉了，或自己被移出去。主人的手機上留著，成員的拿掉。
    func zoneGone(_ ledger: UUID, isOwner: Bool) {
        if saved.leaving[ledger] != nil { left(ledger) }
        guard states[ledger] != nil else { return }
        forget(ledger, tellCloud: false)
        if !isOwner { _ = model?.dropLedger(ledger) }
    }

    /// 離開成了。
    func left(_ ledger: UUID) {
        saved.leaving[ledger] = nil
        save()
    }

    /// 接受了邀請。已經在用的那本直接切過去，回傳 false；要重新下載整本回傳 true。
    func beginJoining(_ ledger: UUID, zoneOwner: String) -> Bool {
        saved.leaving[ledger] = nil
        if states[ledger]?.isReady == true, model?.hasLedger(ledger) == true {
            model?.switchLedger(to: ledger)
            return false
        }
        joining = ledger
        model?.notice(Words.Shared.joining)
        states[ledger] = SharedLedgerState(ledgerId: ledger, isOwner: false, zoneOwner: zoneOwner, isReady: false)
        save(forgetting: [ledger])
        return true
    }

    func failedJoining() {
        joining = nil
        model?.fail(Words.Shared.failedJoin)
    }

    /// 登入的 iCloud 帳號。換了人就停掉原本的共用，手機上的帳都留著，不會送到新帳號。
    func signedIn(_ user: String) {
        if let last = saved.user, last != user {
            for ledger in Array(states.keys) { forget(ledger, tellCloud: false) }
            saved.leaving = [:]
        }
        saved.user = user
        save()
        sendEverything()
    }

    func keepEngine(_ data: Data?, isOwn: Bool) {
        guard !mustRefetch else { return }
        if isOwn { saved.ownEngine = data } else { saved.joinedEngine = data }
        save()
    }

    // MARK: - 存檔

    private func refreshAuthors() {
        var table: [UUID: String] = saved.pastAuthors
        for state in states.values { table.merge(state.otherAuthors) { first, _ in first } }
        if table != authors { authors = table }
    }

    /// 要存的：動過的那幾列，加上其他的進度。
    private func progress(forgetting ledgers: Set<UUID> = []) -> SharedProgress {
        saved.ledgers = states.values.map(\.header)
        saved.settlements = settled.isEmpty ? nil : settled
        var rows: [UUID: [String: SharedLedgerState.Row]] = [:]
        for (id, state) in states where !state.touched.isEmpty {
            rows[id] = Dictionary(uniqueKeysWithValues: state.touched.map { ($0, state.row($0)) })
        }
        return SharedProgress(info: saved, rows: rows, forgotten: ledgers)
    }

    private func markSaved() {
        for id in Array(states.keys) where states[id]?.touched.isEmpty == false { states[id]?.markSaved() }
    }

    /// 沒存成的留在 touched，下次一起存。
    private func save(forgetting ledgers: Set<UUID> = []) {
        guard let model, !model.loadFailed else { return }
        guard (try? model.store.save(progress(forgetting: ledgers))) != nil else { return }
        markSaved()
    }

    // MARK: - 分帳的結清

    private func settledItems(_ ledger: UUID) -> [SharedItem] {
        settled.filter { $0.ledgerId == ledger }.map(SharedItem.settlement)
    }

    private func put(_ record: SplitSettlement) {
        settled.removeAll { $0.id == record.id }
        settled.append(record)
    }

    /// 存一筆結清：剛按的，或收回之後的樣子。跟這本的其他東西一起送給一起記的人。
    func keep(_ record: SplitSettlement) {
        guard states[record.ledgerId] != nil else { return }
        put(record)
        save()
        notice(record.ledgerId, now: Date())
    }

    // MARK: - 畫面測試的假資料

    private func startDemo(_ model: LedgerModel) {
        // -sharedDemoGuest：自己是被邀請的，帳本是小美開的；值是小美買了完整版沒。沒帶就是自己開的。
        let guest = AppConfig.current.sharedDemoGuest
        let ledger = Ledger(name: "家用", color: .green, createdAt: Date()).withOwnerFull(guest)
        let friend = "demo"
        var state = SharedLedgerState(
            ledgerId: ledger.id, isOwner: guest == nil, zoneOwner: guest == nil ? "me" : friend, isReady: false
        )
        state.members = [
            SharedMember(id: "me", name: "多米", isMe: true, isOwner: guest == nil, hasJoined: true),
            SharedMember(id: friend, name: "小美", isMe: false, isOwner: guest != nil, hasJoined: true),
            SharedMember(id: "wait", name: "", isMe: false, isOwner: false, hasJoined: false),
        ]
        func row(_ amount: Int, _ category: String, _ note: String) -> SharedItem {
            .txn(Txn(
                fields: TxnFields(
                    type: .expense, amount: amount, occurredOn: model.today,
                    categoryId: Categories.named(category).id, note: note
                ),
                createdAt: Date(), timeZone: model.days.timeZone.identifier, ledgerId: ledger.id
            ))
        }
        let items: [(SharedItem, String?)] = [
            (.ledger(ledger), nil), (row(320, "飲食", "全聯"), friend), (row(85, "飲食", "豆漿"), nil),
        ]
        for (item, author) in items {
            _ = state.receive(SharedEntry(item: item, editedAt: Date(), author: author, tag: nil))
        }
        states[ledger.id] = state
        finish(ledger.id)
    }
}
