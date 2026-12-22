import Foundation

// 一本共用帳本同步到哪裡了。
// 做法：記住雲端上最後看到的每一份（base）。手機上的跟 base 不一樣，就是還沒送出去的改動。
// 所以記帳、改、刪、拖順序的程式都不用知道有共用這件事；app 中途被關掉，下次打開比一次就補得回來。
// 兩邊都改了同一份：後改的算數，紀錄被蓋掉的樣子留在修改紀錄裡。

/// 雲端上最後看到的一份。
public struct SharedEntry: Codable, Hashable, Sendable {
    public let item: SharedItem
    public let editedAt: Date
    /// 誰第一個記下的。nil 是自己。
    public let author: String?
    /// iCloud 用來認版本的一段資料，原封不動放著。
    public var tag: Data?

    public init(item: SharedItem, editedAt: Date, author: String?, tag: Data?) {
        self.item = item
        self.editedAt = editedAt
        self.author = author
        self.tag = tag
    }
}

public struct SharedLedgerState: Codable, Sendable {
    public let ledgerId: UUID
    /// 自己開的，還是別人邀請加入的。
    public let isOwner: Bool
    /// 這本放在誰的 iCloud。
    public let zoneOwner: String
    /// 加入之後要等整本都下載完才顯示，免得看到一半的帳、固定支出又重記一次。
    public private(set) var isReady: Bool
    /// 整本下載完過一次。
    public private(set) var isWhole: Bool
    public var members: [SharedMember] = []
    public private(set) var base: [String: SharedEntry] = [:]
    /// 還沒送出去的，和什麼時候改的。
    public private(set) var pending: [String: SharedPayload] = [:]

    public init(ledgerId: UUID, isOwner: Bool, zoneOwner: String, isReady: Bool) {
        self.ledgerId = ledgerId
        self.isOwner = isOwner
        self.zoneOwner = zoneOwner
        self.isReady = isReady
        isWhole = isReady
    }

    // MARK: - 手機上的改動

    /// 把手機上這一本現在的樣子跟雲端比一次。回傳這次新發現要送的。
    public mutating func notice(_ items: [SharedItem], now: Date) -> [String] {
        guard isReady else { return [] }
        return compare(items, now: now)
    }

    private mutating func compare(_ items: [SharedItem], now: Date) -> [String] {
        var fresh: [String] = []
        for item in items {
            let key = item.key
            let known = base[key]
            if known?.item == item {
                pending[key] = nil
                continue
            }
            if known == nil, pending[key] == nil, item.isGone { continue }
            if let waiting = pending[key] {
                guard waiting.item != item else { continue }
                // 還沒送出去又改了一次。
                pending[key] = SharedPayload(editedAt: max(now, waiting.editedAt), item: item)
            } else {
                pending[key] = SharedPayload(editedAt: known == nil ? item.naturalStamp : now, item: item)
            }
            fresh.append(key)
        }
        return fresh
    }

    /// 送出去成功。送的途中又改過的話，還會留在 pending，回傳 true 代表要再送一次。
    public mutating func sent(_ key: String, _ entry: SharedEntry) -> Bool {
        base[key] = entry
        if pending[key]?.item == entry.item { pending[key] = nil }
        return pending[key] != nil
    }

    /// 雲端說沒有這一份（被清掉了），下次當成新的送。
    public mutating func forgetTag(_ key: String) {
        base[key]?.tag = nil
    }

    // MARK: - 雲端來的改動

    /// 收到一份。回傳要寫進手機的樣子；手機上不用動就是 nil。
    /// 叫之前要先 notice 過，手機上的改動才不會被當成舊的蓋掉。
    public mutating func receive(_ entry: SharedEntry) -> SharedItem? {
        guard entry.item.fits(ledgerId) else { return nil }
        let key = entry.item.key
        let before = base[key]?.item
        base[key] = entry
        guard isReady else { return nil }
        guard let mine = pending[key] else { return before == entry.item ? nil : entry.item }
        if mine.item == entry.item {
            pending[key] = nil
            return nil
        }
        let mineWins = mine.editedAt == entry.editedAt
            ? mine.item.tieBreaker > entry.item.tieBreaker
            : mine.editedAt > entry.editedAt
        let stamp = max(mine.editedAt, entry.editedAt)
        let merged = mineWins
            ? mine.item.absorbing(entry.item, at: stamp)
            : entry.item.absorbing(mine.item, at: stamp)
        pending[key] = merged == entry.item ? nil : SharedPayload(editedAt: stamp, item: merged)
        return merged == mine.item ? nil : merged
    }

    /// 第一次整本下載完。local 是手機上原本就有的（第一次加入是空的）。回傳要寫進手機的。
    public mutating func finishFirstFetch(local: [SharedItem], now: Date) -> [SharedItem] {
        guard !isReady else { return [] }
        isReady = true
        isWhole = true
        let arrived = base
        // 先當成雲端什麼都沒有，手機上的改動才會照資料本身的時間算，不會全部變成「剛剛改的」。
        base = [:]
        _ = compare(local, now: now)
        let existing = Dictionary(local.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        var writes: [SharedItem] = []
        for (key, entry) in arrived {
            if let item = receive(entry), existing[key] != item { writes.append(item) }
        }
        return writes
    }

    /// 收到的寫不進手機。先停下來，下次用 finishFirstFetch 重新比一次，免得把手機上舊的當成新改的送出去。
    public mutating func restart() {
        isReady = false
        pending = [:]
    }

    // MARK: - 給畫面用的

    /// 別人記的那幾筆：紀錄的編號 → 記的人。自己記的不在裡面。
    public var otherAuthors: [UUID: String] {
        var table: [UUID: String] = [:]
        for entry in base.values {
            if case .txn(let row) = entry.item, let author = entry.author { table[row.id] = author }
        }
        return table
    }
}
