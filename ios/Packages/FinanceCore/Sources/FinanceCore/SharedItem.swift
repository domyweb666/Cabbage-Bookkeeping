import Foundation

// 共用帳本（多米 2026-12-22，規劃在 docs/共用帳本規劃-2026-12-22.md）。
// 一本帳裡要送給別人的東西，不管是紀錄還是預算，都包成一種 SharedItem。雲端只看得到編號和一段資料。
// 兩邊的改動怎麼合在 SharedLedgerState.swift。這兩個檔只有算法，不碰 iCloud。

/// 自己加的分類。送名字、圖示、每週喊價算在哪一組；那個人的順序、放不放進常用不送。
public struct SharedCategory: Codable, Hashable, Sendable {
    public let id: UUID
    public let type: TxType
    public let name: String
    public let icon: String
    public let createdAt: Date
    /// 每週喊價算在哪一組，寫法照 CustomCategory.bidGroupCode。舊版沒有這一欄：舊版收到會略過，舊版送來的讀成 nil。
    public let bidGroupCode: String?

    public init(
        id: UUID, type: TxType, name: String, icon: String, createdAt: Date, bidGroupCode: String? = nil
    ) {
        self.id = id
        self.type = type
        self.name = name
        self.icon = icon
        self.createdAt = createdAt
        self.bidGroupCode = bidGroupCode
    }
}

public enum SharedItem: Codable, Hashable, Sendable {
    case ledger(Ledger)
    case txn(Txn)
    case budget(Budget)
    case fixed(FixedExpense)
    case savings(SavingsGoal)
    case category(SharedCategory)
    /// 分帳按過的結清（2026-12-25 加的）。沒有這一種的舊版收到時解不出來，會整份略過，其他的照收。
    case settlement(SplitSettlement)

    /// 雲端上的編號。不同種類的不會撞在一起。
    public var key: String {
        switch self {
        case .ledger(let item): return "ledger-" + item.id.uuidString
        case .txn(let item): return "txn-" + item.id.uuidString
        case .budget(let item): return "budget-" + item.id.uuidString
        case .fixed(let item): return "fixed-" + item.id.uuidString
        case .savings(let item): return "savings-" + item.id.uuidString
        case .category(let item): return "category-" + item.id.uuidString
        case .settlement(let item): return "settle-" + item.id.uuidString
        }
    }

    /// 收到的東西能不能收：要真的是這一本的，金額不能是負的。別人傳來的資料不能動到其他帳本。
    public func fits(_ ledger: UUID) -> Bool {
        switch self {
        // 旅行帳本的匯率要是正的；壞掉的不收，免得整本的台幣金額變成 0。
        case .ledger(let item): return item.id == ledger && item.deletedAt == nil && (item.travel?.isValid ?? true)
        case .txn(let item): return item.belongs(to: ledger) && item.amount > 0
        case .budget(let item): return item.belongs(to: ledger) && item.amount >= 0
        case .fixed(let item): return item.belongs(to: ledger) && item.amount > 0
        case .savings(let item): return item.belongs(to: ledger) && item.target > 0
        case .category(let item): return !item.name.isEmpty
        case .settlement(let item):
            return item.ledgerId == ledger && item.total >= 0 && !item.transfers.contains { $0.amount <= 0 }
        }
    }

    /// 刪掉了。還沒送出去過的就不用送。
    var isGone: Bool {
        switch self {
        case .ledger(let item): return item.deletedAt != nil
        // 固定支出自動記的，刪了也要讓對方知道，不然對方的手機會再記一次。
        case .txn(let item): return item.deletedAt != nil && item.fixed == nil
        case .savings(let item): return item.deletedAt != nil
        // 按了又馬上收回、還沒送出去過的結清，不用送。
        case .settlement(let item): return item.deletedAt != nil
        case .budget, .fixed, .category: return false
        }
    }

    /// 不知道什麼時候改的（第一次送、同步的檔案不見了），就從資料本身看。
    /// 固定支出自動記的、沒人動過的算最早：兩支手機都會記，誰改過就用誰的。
    var naturalStamp: Date {
        switch self {
        case .ledger(let item): return item.createdAt
        case .txn(let item):
            let changed: [Date] = [item.deletedAt, item.revisions.map(\.replacedAt).max()].compactMap { $0 }
            if let last = changed.max() { return last }
            return item.fixed == nil ? item.createdAt : Date(timeIntervalSinceReferenceDate: 0)
        case .budget(let item): return item.createdAt
        case .fixed(let item): return item.createdAt
        case .savings(let item): return item.deletedAt ?? item.createdAt
        case .category(let item): return item.createdAt
        case .settlement(let item): return item.deletedAt ?? item.settledAt
        }
    }

    /// 一樣晚的時候用來決定聽誰的。兩支手機算出來一定一樣。
    var tieBreaker: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(self) else { return key }
        return String(decoding: data, as: UTF8.self)
    }

    /// 兩邊都改過、聽這一份的：紀錄被蓋掉的那個樣子留進修改紀錄，其他種類直接用這一份。
    /// 紀錄還會一欄一欄合：base 是兩邊改之前的樣子，只有一邊改過的欄位不會被蓋掉。
    func absorbing(_ loser: SharedItem, base: SharedItem?, at date: Date) -> SharedItem {
        if case .txn(let mine) = self, case .txn(let other) = loser {
            var before: Txn?
            if case .txn(let row)? = base { before = row }
            return .txn(mine.absorbing(other, base: before, at: date))
        }
        return self
    }

    /// 帳本上「主人買了沒」那一欄不看誰後改，照 source 的：主人的手機給自己那一份，成員的手機給雲端來的那一份。
    /// source 沒有這欄就不動。不是帳本也不動。
    func takingOwnerFull(from source: SharedItem) -> SharedItem {
        guard case .ledger(let ledger) = self, case .ledger(let other) = source,
              let bought = other.ownerFull else { return self }
        return .ledger(ledger.withOwnerFull(bought))
    }
}

/// 一起記的人。
public struct SharedMember: Codable, Hashable, Identifiable, Sendable {
    /// iCloud 給的編號。
    public let id: String
    /// iCloud 上的名字。對方沒公開就是空的。
    public let name: String
    public let isMe: Bool
    public let isOwner: Bool
    /// 邀請了但還沒加入是 false。
    public let hasJoined: Bool

    public init(id: String, name: String, isMe: Bool, isOwner: Bool, hasJoined: Bool) {
        self.id = id
        self.name = name
        self.isMe = isMe
        self.isOwner = isOwner
        self.hasJoined = hasJoined
    }
}

/// 送上雲端的那一段資料。
public struct SharedPayload: Codable, Hashable, Sendable {
    public let editedAt: Date
    public let item: SharedItem

    public init(editedAt: Date, item: SharedItem) {
        self.editedAt = editedAt
        self.item = item
    }
}
