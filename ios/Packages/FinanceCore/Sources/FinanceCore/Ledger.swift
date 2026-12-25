import Foundation

// 帳本：紀錄、預算、固定支出、存錢每本分開；常用分類（CategoryBook）大家共用。
// 之後 iCloud 共享會一本一本共享，所以帳本的編號一建好就不換，每筆紀錄都帶著它屬於哪一本。

/// 帳本的顏色。存的是名字，畫面再對到 Theme 的顏色，以後換色票不用搬資料。
public enum LedgerColor: String, Codable, CaseIterable, Sendable {
    case plum, terracotta, blue, olive, violet, green
}

public struct Ledger: Codable, Identifiable, Hashable, Sendable {
    public static let currentSchema = 1
    /// 「我的帳本」：多帳本以前的紀錄都在這本。編號固定，舊紀錄的 ledgerId 是 nil 也算這本。
    public static let mainID = UUID(uuid: (0xBA, 0x1C, 0xA1, 0, 0, 0, 0x40, 0, 0x80, 0, 0, 0, 0, 0, 0, 0x01))
    public static let mainName = "我的帳本"
    public static let maxNameLength = 12

    public let id: UUID
    public private(set) var name: String
    public private(set) var color: LedgerColor
    public let createdAt: Date
    /// 刪掉的那一刻。刪掉的帳本留著，裡面的紀錄才找得到自己屬於哪一本。
    public var deletedAt: Date?
    public let schemaVersion: Int
    /// 旅行帳本才有：記的是哪一國的錢、匯率多少（Travel.swift）。一般的帳本是 nil，存檔裡也不會多這一欄。
    /// 舊資料沒有這欄，讀出來是 nil；舊版 app 讀到有這欄的會略過，當成一般的帳本。
    public private(set) var travel: TravelMoney?
    /// 共用帳本才有：開這本的人（主人）買了完整版沒。只有主人的手機會寫，一起記的人只讀，靠它進分帳。
    /// 沒共用過的帳本是 nil，存檔裡也不會多這一欄；舊資料讀出來是 nil，舊版 app 讀到會略過。
    public private(set) var ownerFull: Bool?

    public init(id: UUID = UUID(), name: String, color: LedgerColor, createdAt: Date) {
        self.id = id
        self.name = Self.clean(name)
        self.color = color
        self.createdAt = createdAt
        self.deletedAt = nil
        self.schemaVersion = Self.currentSchema
    }

    /// 還沒改過名字時的「我的帳本」。不用存，讀的時候補上。
    public static let main = Ledger(
        id: mainID, name: mainName, color: .plum, createdAt: Date(timeIntervalSince1970: 0)
    )

    public var isMain: Bool { id == Self.mainID }

    public func renamed(_ name: String, color: LedgerColor) -> Ledger {
        var copy = self
        copy.name = Self.clean(name)
        copy.color = color
        return copy
    }

    /// 換成旅行帳本，或改匯率。名字、顏色、編號都不動。
    public func withTravel(_ money: TravelMoney?) -> Ledger {
        var copy = self
        copy.travel = money
        return copy
    }

    /// 主人買了完整版沒。名字、顏色、編號都不動。
    public func withOwnerFull(_ bought: Bool?) -> Ledger {
        var copy = self
        copy.ownerFull = bought
        return copy
    }

    /// 同步收到的帳本，「主人買了沒」那一欄不照收到的：
    /// 主人的手機留自己寫的（別人送回來的不算；手機上還沒有才先用收到的）；
    /// 成員的手機照收到的，收到的沒有這欄（舊版 app 改名字再送回來會不見）才留手機上原本的。
    public func keepingOwnerFull(from old: Ledger?, isOwner: Bool) -> Ledger {
        if isOwner { return withOwnerFull(old?.ownerFull ?? ownerFull) }
        guard ownerFull == nil, let kept = old?.ownerFull else { return self }
        return withOwnerFull(kept)
    }

    /// 前後空白拿掉，太長的截掉。
    public static func clean(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNameLength))
    }
}

/// 帶著帳本編號的資料：紀錄、預算、固定支出、存錢。
public protocol LedgerOwned {
    /// nil 是「我的帳本」（多帳本以前的資料沒有這欄）。
    var ledgerId: UUID? { get }
}

extension LedgerOwned {
    /// 屬於哪一本。nil 算「我的帳本」。
    public var ledgerKey: UUID { ledgerId ?? Ledger.mainID }

    public func belongs(to ledger: UUID) -> Bool { ledgerKey == ledger }
}

extension Txn: LedgerOwned {}
extension Budget: LedgerOwned {}
extension FixedExpense: LedgerOwned {}

public enum Ledgers {
    /// 還在用的帳本，「我的帳本」在最前面，其他照建立的先後。沒存過「我的帳本」就補上預設的。
    public static func alive(_ saved: [Ledger]) -> [Ledger] {
        var all = saved
        if !all.contains(where: \.isMain) { all.append(.main) }
        return all.filter { $0.deletedAt == nil }
            .sorted { ($0.isMain ? 0 : 1, $0.createdAt) < ($1.isMain ? 0 : 1, $1.createdAt) }
    }

    /// 帳本的名字。找不到（例如資料壞了）就算「我的帳本」。
    public static func name(of id: UUID, in saved: [Ledger]) -> String {
        saved.first { $0.id == id }?.name ?? Ledger.mainName
    }

    public enum Problem: Equatable, Sendable {
        case empty
        case duplicate
    }

    /// 名字能不能用：空的不行，跟還在用的另一本同名不行。
    public static func problem(with name: String, in saved: [Ledger], excluding id: UUID? = nil) -> Problem? {
        let cleaned = Ledger.clean(name)
        if cleaned.isEmpty { return .empty }
        if alive(saved).contains(where: { $0.id != id && $0.name == cleaned }) { return .duplicate }
        return nil
    }
}
