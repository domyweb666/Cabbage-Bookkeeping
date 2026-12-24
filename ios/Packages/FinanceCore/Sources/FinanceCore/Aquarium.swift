import Foundation

// 白菜水族館（多米 2026-12-20）：一個魚缸就是一個預算分類，記一筆是一條魚，調缸就是調預算。
// 多米 2026-12-22 玩過網頁試玩版之後改玩法：水是剩下的錢；有記帳的那天晚上自動放飼料，隔天早上看誰來過（AquariumNight.swift）。
// 資源只從真實的記帳行為來：有記帳的那天有飼料（一天一次），對帳、月結給珍珠。
// 花得多、記得多都不會多拿；魚不會死不會餓；拿到的不收回。
// 這幾個 Aquarium 開頭的檔只有定義和算法，不碰存檔和畫面。名字和說明的字在 App 的 Words，用代號取。
// 數值集中在 AquariumParams 和兩張目錄表（Fish.all、Decor.all），要調只改那裡。

/// 水族館的數值。都是初版，改這裡就好。
public struct AquariumParams: Hashable, Sendable {
    /// 對帳給幾顆珍珠（一週一次）。
    public var pearlsPerReconcile = 5
    /// 月結給幾顆珍珠。
    public var pearlsPerMonthClose = 10
    /// 打開固定缸、儲蓄深海各要幾顆珍珠。
    public var tankCost = 30
    /// 日常缸最多幾個。
    public var maxDailyTanks = 4
    /// 花到預算的百分之幾算「水淺了」。
    public var crowdedPercent = 85
    /// 一缸最多畫幾條小魚。
    public var maxFishDrawn = 12
    /// 一種魚來幾次就住下來。
    public var homeAt = 5
    /// 沒訂預算的缸沒有水位，算牠剩這麼多（百分之幾）：不挑水的魚照樣會來。
    public var noBudgetWater = 30
    /// 儲蓄深海到過百分之幾，飼料才放得進去（燈籠魚的條件）。再淺沒有魚。
    public var deepSpotMin = 25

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

/// 水族館的進度，全 app 一份。只會增加；拿到的不收回。
public struct AquariumState: Codable, Hashable, Sendable {
    /// 2：晚上放飼料那一版（2026-12-22）。1 的存檔讀進來時由 upgrade 換過來。
    public static let currentSchema = 2

    /// 第一次打開水族館那天。nil 是還沒開始。
    public var startedOn: String?
    /// 舊玩法的飼料份數（孵化用的）。新玩法不看，留著不刪。
    public var feedEarned: Int
    public var feedSpent: Int
    public var pearlsEarned: Int
    public var pearlsSpent: Int
    /// 最後一次有飼料的那天（一天一次）。那天晚上會有魚來。
    public var lastFedDay: String?
    /// 最後一次拿對帳珍珠那一週的週一（一週一次）。
    public var lastPearlWeek: String?
    /// 月結過的月份（yyyy-MM）→ 月結那天。
    public var closedMonths: [String: String]
    /// 魚代號 → 來過幾次、哪天來的。揭曉了才記進來。
    public var visits: [String: FishVisit]
    /// 魚代號 → 住下來那天。舊版孵出來的也算住下來（存檔裡的欄位名字照舊叫 hatched）。
    public var settled: [String: String]
    /// 魚代號 → 圖鑑上已經補出來的線索。
    public var clues: [String: [FishWish.Key]]
    /// 今晚的飼料放哪一缸（NightSpot.id）。nil 是自動放在水最多的那一缸。過了一晚就回到自動。
    public var bait: String?
    /// 最後算過哪一晚。
    public var lastNight: String?
    /// 來過、還沒揭曉的，舊的在前。
    public var guests: [NightGuest]
    /// 用珍珠打開的缸（SpecialTank.rawValue）→ 打開那天。
    public var opened: [String: String]
    /// 造景代號 → 買的那天。
    public var decor: [String: String]
    /// 造景代號 → 擺在哪一缸（TankStatus.id）。沒選過、或那一缸不在了，就照順序平均分。
    public var decorTank: [String: String]
    /// 每調一次缸記一個日子。
    public var moves: [String]
    /// 儲蓄深海最深到過百分之幾（0 到 100）。
    public var deepest: Int
    /// 每週喊價的進度（WeeklyBid.swift）。
    public var bids: WeeklyBidState
    /// 經營水族館的進度（Museum.swift）。nil 是還沒從舊的換過去。
    public var museum: MuseumState?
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
        visits = [:]
        settled = [:]
        clues = [:]
        bait = nil
        lastNight = nil
        guests = []
        opened = [:]
        decor = [:]
        decorTank = [:]
        moves = []
        deepest = 0
        bids = WeeklyBidState()
        museum = nil
        schemaVersion = Self.currentSchema
    }

    private enum CodingKeys: String, CodingKey {
        case startedOn, feedEarned, feedSpent, pearlsEarned, pearlsSpent, lastFedDay, lastPearlWeek
        case closedMonths, visits, clues, bait, lastNight, guests, opened, decor, decorTank, moves, deepest
        case bids, museum, schemaVersion
        case settled = "hatched"
    }

    /// 只有舊存檔才有的欄位：遇到那天、每月訪客。
    private enum OldKeys: String, CodingKey {
        case met, visitors
    }

    /// 舊版的每月訪客，只看得到換過來要用的兩欄。
    private struct OldVisitor: Decodable {
        let kind: String
        let stayed: Bool?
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
        visits = try box.decodeIfPresent([String: FishVisit].self, forKey: .visits) ?? [:]
        settled = try box.decodeIfPresent([String: String].self, forKey: .settled) ?? [:]
        // 比這一版新的線索、客人讀不懂時，只丟掉那一欄，其他進度照留。
        clues = (try? box.decodeIfPresent([String: [FishWish.Key]].self, forKey: .clues)) ?? [:]
        bait = try box.decodeIfPresent(String.self, forKey: .bait)
        lastNight = try box.decodeIfPresent(String.self, forKey: .lastNight)
        guests = (try? box.decodeIfPresent([NightGuest].self, forKey: .guests)) ?? []
        opened = try box.decodeIfPresent([String: String].self, forKey: .opened) ?? [:]
        decor = try box.decodeIfPresent([String: String].self, forKey: .decor) ?? [:]
        decorTank = try box.decodeIfPresent([String: String].self, forKey: .decorTank) ?? [:]
        moves = try box.decodeIfPresent([String].self, forKey: .moves) ?? []
        deepest = try box.decodeIfPresent(Int.self, forKey: .deepest) ?? 0
        // 舊存檔沒有這一欄。讀壞了只丟喊價，其他進度照留。
        bids = (try? box.decodeIfPresent(WeeklyBidState.self, forKey: .bids)) ?? WeeklyBidState()
        // 讀壞了當作還沒換，下次打開再從舊進度換一次。
        museum = try? box.decodeIfPresent(MuseumState.self, forKey: .museum)
        schemaVersion = try box.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        guard schemaVersion < Self.currentSchema else { return }
        let old = try decoder.container(keyedBy: OldKeys.self)
        let met = (try? old.decodeIfPresent([String: String].self, forKey: .met)) ?? [:]
        let visitors = (try? old.decodeIfPresent([String: OldVisitor].self, forKey: .visitors)) ?? [:]
        // 沒留下來的（stayed 是 false）不算；還沒結算的那一隻算牠來過。
        let stayed = visitors.filter { $0.value.stayed != false }.mapValues { $0.kind }
        upgrade(met: met, visitors: stayed)
    }

    /// 舊玩法的進度換成新的：遇到過、孵出來的、留下來的訪客都算來過一次，孵出來的照樣住在缸裡。
    /// met 是魚代號 → 遇到那天；visitors 是月份（yyyy-MM）→ 訪客的種類。
    private mutating func upgrade(met: [String: String], visitors: [String: String]) {
        for (id, day) in settled.merging(met, uniquingKeysWith: { _, metDay in metDay }) where visits[id] == nil {
            visits[id] = FishVisit(times: 1, first: day, last: day)
        }
        let ids = ["puffer": "V01", "seahorse": "V02", "sunfish": "V03"]
        for month in visitors.keys.sorted() {
            guard let kind = visitors[month], let id = ids[kind] else { continue }
            let day = month + "-28"
            var visit = visits[id] ?? FishVisit(times: 0, first: day, last: day)
            visit.times += 1
            visit.last = day
            visits[id] = visit
        }
        schemaVersion = Self.currentSchema
    }

    /// 手上的珍珠。
    public var pearls: Int { max(0, pearlsEarned - pearlsSpent) }

    public var hasStarted: Bool { startedOn != nil }
}

extension AquariumState {
    /// 來過沒有（揭曉過的才算）。
    public func hasMet(_ fish: Fish) -> Bool { visits[fish.id] != nil }

    /// 住下來了沒。
    public func livesHere(_ fish: Fish) -> Bool { settled[fish.id] != nil }

    /// 來過幾次。
    public func times(_ fish: Fish) -> Int { visits[fish.id]?.times ?? 0 }

    public func isOpen(_ tank: SpecialTank) -> Bool { opened[tank.rawValue] != nil }

    public func owns(_ item: Decor) -> Bool { decor[item.id] != nil }

    /// 某一種缸裡住下來的魚，照目錄順序。
    public func swimming(in tank: Fish.Tank) -> [Fish] {
        Fish.of(tank).filter { settled[$0.id] != nil }
    }
}

/// 月份（yyyy-MM）的小算術。只有加減乘除，不用 Calendar。
enum AquariumMonths {
    /// "2026-12-20" 或 "2026-12" → "2026-12"
    static func key(_ day: String) -> String {
        String(day.prefix(7))
    }
}
