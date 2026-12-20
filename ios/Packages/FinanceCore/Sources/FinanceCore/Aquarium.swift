import Foundation

// 白菜水族館（多米 2026-12-20）：一個魚缸就是一個預算分類，記一筆是一條魚，調缸就是調預算。
// 資源只從真實的記帳行為來：有記帳的那天給飼料（一天一次），對帳、月結給珍珠。
// 花得多、記得多都不會多拿；魚不會死不會餓；拿到的不收回。
// 這幾個 Aquarium 開頭的檔只有定義和算法，不碰存檔和畫面。名字和說明的字在 App 的 Words，用代號取。
// 數值集中在 AquariumParams 和兩張目錄表（Fish.all、Decor.all），要調只改那裡。

/// 水族館的數值。都是初版，改這裡就好。
public struct AquariumParams: Hashable, Sendable {
    /// 有記帳的那天給幾份飼料（一天一次）。
    public var feedPerDay = 3
    /// 對帳給幾顆珍珠（一週一次）。
    public var pearlsPerReconcile = 5
    /// 月結給幾顆珍珠。
    public var pearlsPerMonthClose = 10
    /// 打開固定缸、儲蓄深海各要幾顆珍珠。
    public var tankCost = 30
    /// 日常缸最多幾個。
    public var maxDailyTanks = 4
    /// 花到預算的百分之幾算「好擠」。
    public var crowdedPercent = 85
    /// 一個月對帳幾次以上才算「對過帳的月份」。
    public var reconciledMonthMin = 2
    /// 一缸最多畫幾條小魚。
    public var maxFishDrawn = 12
    /// 準時海馬：上個月對帳不到這麼多次才會來。
    public var seahorseReconcileCap = 4

    public init() {}

    public static let standard = AquariumParams()
}

/// 要用珍珠打開的缸。
public enum SpecialTank: String, Codable, CaseIterable, Sendable {
    /// 固定缸：有還在用的固定支出才能開。
    case fixed
    /// 儲蓄深海：有進行中的存錢才能開。
    case deep
}

/// 每月訪客。
public enum Visitor {
    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// 節制河豚：上個月花最多的那一類，這個月花得比上個月少就留下。
        case puffer
        /// 準時海馬：這個月對帳次數比上個月多就留下。
        case seahorse
        /// 勤快翻車魚：這個月有記帳的日子比上個月多就留下。
        case sunfish
    }
}

/// 某個月來的那一隻訪客。
public struct VisitorRecord: Codable, Hashable, Sendable, LedgerOwned {
    public let kind: Visitor.Kind
    /// 出題時那本帳。
    public let ledgerId: UUID?
    /// 河豚看的是哪一類。其他兩種是 nil。
    public let categoryId: UUID?
    /// 上個月的數字。
    public let baseline: Int
    /// 留下來了沒。nil 是那個月還沒過完、還沒結算。
    public var stayed: Bool?

    public init(kind: Visitor.Kind, ledgerId: UUID?, categoryId: UUID? = nil, baseline: Int, stayed: Bool? = nil) {
        self.kind = kind
        self.ledgerId = ledgerId
        self.categoryId = categoryId
        self.baseline = baseline
        self.stayed = stayed
    }
}

/// 水族館的進度，全 app 一份。只會增加；拿到的不收回。
public struct AquariumState: Codable, Hashable, Sendable {
    public static let currentSchema = 1

    /// 第一次打開水族館那天。nil 是還沒開始（飼料從這天起算）。
    public var startedOn: String?
    public var feedEarned: Int
    public var feedSpent: Int
    public var pearlsEarned: Int
    public var pearlsSpent: Int
    /// 最後一次拿飼料那天（一天一次）。
    public var lastFedDay: String?
    /// 最後一次拿對帳珍珠那一週的週一（一週一次）。
    public var lastPearlWeek: String?
    /// 月結過的月份（yyyy-MM）→ 月結那天。
    public var closedMonths: [String: String]
    /// 魚代號 → 條件做到那天（圖鑑「你是怎麼遇到牠的」的日期）。
    public var met: [String: String]
    /// 魚代號 → 孵出來那天。
    public var hatched: [String: String]
    /// 用珍珠打開的缸（SpecialTank.rawValue）→ 打開那天。
    public var opened: [String: String]
    /// 造景代號 → 買的那天。
    public var decor: [String: String]
    /// 每調一次缸記一個日子。
    public var moves: [String]
    /// 月份（yyyy-MM）→ 那個月的訪客。
    public var visitors: [String: VisitorRecord]
    /// 儲蓄深海最深到過百分之幾（0 到 100）。
    public var deepest: Int
    public var schemaVersion: Int

    public init() {
        startedOn = nil
        feedEarned = 0
        feedSpent = 0
        pearlsEarned = 0
        pearlsSpent = 0
        lastFedDay = nil
        lastPearlWeek = nil
        closedMonths = [:]
        met = [:]
        hatched = [:]
        opened = [:]
        decor = [:]
        moves = []
        visitors = [:]
        deepest = 0
        schemaVersion = Self.currentSchema
    }

    private enum CodingKeys: String, CodingKey {
        case startedOn, feedEarned, feedSpent, pearlsEarned, pearlsSpent, lastFedDay, lastPearlWeek
        case closedMonths, met, hatched, opened, decor, moves, visitors, deepest, schemaVersion
    }

    /// 之後可能加欄位：每一欄都是「有就讀、沒有用初值」，舊資料少幾欄也讀得出來。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        startedOn = try box.decodeIfPresent(String.self, forKey: .startedOn)
        feedEarned = try box.decodeIfPresent(Int.self, forKey: .feedEarned) ?? 0
        feedSpent = try box.decodeIfPresent(Int.self, forKey: .feedSpent) ?? 0
        pearlsEarned = try box.decodeIfPresent(Int.self, forKey: .pearlsEarned) ?? 0
        pearlsSpent = try box.decodeIfPresent(Int.self, forKey: .pearlsSpent) ?? 0
        lastFedDay = try box.decodeIfPresent(String.self, forKey: .lastFedDay)
        lastPearlWeek = try box.decodeIfPresent(String.self, forKey: .lastPearlWeek)
        closedMonths = try box.decodeIfPresent([String: String].self, forKey: .closedMonths) ?? [:]
        met = try box.decodeIfPresent([String: String].self, forKey: .met) ?? [:]
        hatched = try box.decodeIfPresent([String: String].self, forKey: .hatched) ?? [:]
        opened = try box.decodeIfPresent([String: String].self, forKey: .opened) ?? [:]
        decor = try box.decodeIfPresent([String: String].self, forKey: .decor) ?? [:]
        moves = try box.decodeIfPresent([String].self, forKey: .moves) ?? []
        // 訪客是比這一版新的種類（讀不懂）時，只丟掉訪客，其他進度照留。
        let guests = try? box.decodeIfPresent([String: VisitorRecord].self, forKey: .visitors)
        visitors = guests ?? [:]
        deepest = try box.decodeIfPresent(Int.self, forKey: .deepest) ?? 0
        schemaVersion = try box.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? Self.currentSchema
    }

    /// 手上的飼料。
    public var feed: Int { max(0, feedEarned - feedSpent) }

    /// 手上的珍珠。
    public var pearls: Int { max(0, pearlsEarned - pearlsSpent) }

    public var hasStarted: Bool { startedOn != nil }
}

extension AquariumState {
    public func hasMet(_ fish: Fish) -> Bool { met[fish.id] != nil }

    public func hasHatched(_ fish: Fish) -> Bool { hatched[fish.id] != nil }

    public func isOpen(_ tank: SpecialTank) -> Bool { opened[tank.rawValue] != nil }

    public func owns(_ item: Decor) -> Bool { decor[item.id] != nil }

    /// 某一種缸裡孵出來的魚，照目錄順序。
    public func swimming(in tank: Fish.Tank) -> [Fish] {
        Fish.of(tank).filter { hatched[$0.id] != nil }
    }

    /// 訪客簿：留下來的訪客，月份舊的在前。
    public var guestbook: [(month: String, record: VisitorRecord)] {
        var list: [(month: String, record: VisitorRecord)] = []
        for month in visitors.keys.sorted() {
            if let record = visitors[month], record.stayed == true {
                list.append((month: month, record: record))
            }
        }
        return list
    }
}

/// 月份（yyyy-MM）的小算術。只有加減乘除，不用 Calendar。
enum AquariumMonths {
    /// "2026-12-20" 或 "2026-12" → "2026-12"
    static func key(_ day: String) -> String {
        String(day.prefix(7))
    }

    /// 前一個月。"2026-01" → "2025-12"。看不懂就原樣回傳。
    static func previous(_ month: String) -> String {
        // Savings.monthIndex 是「年 × 12 + 月（1 到 12）」；減 1 變成從 0 數的月份序號，再減 1 是前一個月。
        let index = Savings.monthIndex(month) - 2
        guard index >= 0 else { return key(month) }
        return String(format: "%04d-%02d", index / 12, index % 12 + 1)
    }
}
