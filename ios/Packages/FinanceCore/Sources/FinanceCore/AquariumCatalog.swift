import Foundation

// 水族館的兩張目錄表：魚（圖鑑 21 種）和造景（8 種）。
// 代號定了就不改（存檔、字串、之後的圖檔都用它）。條件和價錢是初版，要調只改這兩張表。
// 稀有度只等於條件難度：沒有機率、沒有抽卡。

/// 一種魚喜歡什麼。全部符合，牠才會來。
public enum FishWish: Hashable, Sendable {
    /// 圖鑑的線索一條一條補，存檔記的是補過哪一種。
    public enum Key: String, Codable, Sendable {
        case tank, water, decor, day, depth
    }

    /// 只去這一組分類的缸（TxCategory.group）。沒有這一組的缸的人，哪一缸牠都肯去。
    case group(String)
    /// 只去固定缸、儲蓄深海。
    case special(SpecialTank)
    /// 水剩百分之幾以上。
    case waterAtLeast(Int)
    /// 水剩不到百分之幾。
    case waterBelow(Int)
    /// 旁邊要有其中一種造景（代號）。
    case decor([String])
    /// 幾號以後。
    case day(Int)
    /// 儲蓄深海到過百分之幾。
    case depth(Int)

    public var key: Key {
        switch self {
        case .group, .special: return .tank
        case .waterAtLeast, .waterBelow: return .water
        case .decor: return .decor
        case .day: return .day
        case .depth: return .depth
        }
    }

    /// 圖鑑一開始就寫出來、不用猜的：要先打開的缸、深海要多深。
    public var isOpen: Bool {
        switch self {
        case .special, .depth: return true
        default: return false
        }
    }
}

/// 圖鑑裡的一種魚。
public struct Fish: Identifiable, Hashable, Sendable {
    /// 會去哪一種缸。
    public enum Tank: String, CaseIterable, Sendable {
        /// 日常缸：第一天就有。
        case daily
        /// 固定缸。
        case fixed
        /// 儲蓄深海。
        case deep
    }

    /// 代號：D 日常、F 固定、S 深海、V 以前的每月訪客。
    public let id: String
    public let tank: Tank
    public let wishes: [FishWish]

    init(_ id: String, _ tank: Tank, _ wishes: FishWish...) {
        self.id = id
        self.tank = tank
        self.wishes = wishes
    }

    /// 以前的每月訪客，圖檔照舊的名字。
    private static let visitorArt = ["V01": "puffer", "V02": "seahorse", "V03": "sunfish"]

    /// 魚的圖在 Assets 裡的名字。還沒有圖時畫面用程式畫。
    public var imageName: String {
        if let old = Self.visitorArt[id] { return "Visitor-" + old }
        return "Fish-" + id
    }

    /// 轉身圖在 Assets 裡的名字。
    public var sheetName: String {
        if let old = Self.visitorArt[id] { return "VisitorSheet-" + old }
        return "FishSheet-" + id
    }
}

extension Fish {
    /// 條件照網頁試玩版（design/aquarium/play/rules.js，多米 2026-12-22 玩過說好玩）。
    /// 大的造景可以代替小的，買大的才不會白買。
    public static let all: [Fish] = [
        // 日常缸
        Fish("D01", .daily, .waterAtLeast(20)), // 孔雀魚
        Fish("D02", .daily, .group("吃喝"), .waterAtLeast(50)), // 小丑魚
        Fish("D03", .daily, .group("購物"), .waterAtLeast(50)), // 蝴蝶魚
        Fish("D04", .daily, .group("吃喝"), .waterAtLeast(50), .decor(["G04", "G06"])), // 海龜
        Fish("D05", .daily, .waterBelow(40)), // 清潔蝦
        Fish("D06", .daily, .group("玩樂"), .waterAtLeast(50)), // 鸚哥魚
        Fish("D07", .daily, .group("交通"), .waterAtLeast(50), .decor(["G02", "G08"])), // 魟魚
        Fish("D08", .daily, .waterAtLeast(80), .day(10)), // 藍倒吊
        Fish("D09", .daily, .group("購物"), .waterAtLeast(40), .decor(["G01", "G06"])), // 神仙魚
        Fish("D10", .daily, .group("交通"), .waterAtLeast(30)), // 雀鯛
        Fish("D11", .daily, .group("玩樂"), .waterAtLeast(30), .decor(["G04", "G07"])), // 獅子魚
        Fish("D12", .daily, .group("交通"), .waterAtLeast(70)), // 飛魚
        Fish("F02", .daily, .waterBelow(40), .decor(["G03", "G07"])), // 寄居蟹
        Fish("F03", .daily, .waterBelow(15)), // 海星
        Fish("V01", .daily, .group("吃喝"), .waterAtLeast(30), .day(20)), // 河豚
        Fish("V02", .daily, .group("玩樂"), .waterAtLeast(20), .decor(["G01", "G05"])), // 海馬
        Fish("V03", .daily, .waterAtLeast(60), .day(25)), // 翻車魚
        // 固定缸
        Fish("F01", .fixed, .special(.fixed)), // 海葵
        // 儲蓄深海
        Fish("S01", .deep, .special(.deep), .depth(25)), // 燈籠魚
        Fish("S02", .deep, .special(.deep), .depth(50)), // 鮟鱇魚
        Fish("S03", .deep, .special(.deep), .depth(100)), // 皇帶魚
    ]

    /// 用代號找。不認得的代號（例如比這一版新的紀錄）回傳 nil。
    public static func named(_ id: String) -> Fish? {
        all.first { $0.id == id }
    }

    public static func of(_ tank: Tank) -> [Fish] {
        all.filter { $0.tank == tank }
    }
}

/// 一種造景，用珍珠買。
public struct Decor: Identifiable, Hashable, Sendable {
    /// 代號：G 開頭。
    public let id: String
    /// 要幾顆珍珠。
    public let cost: Int

    init(_ id: String, cost: Int) {
        self.id = id
        self.cost = cost
    }

    /// 造景的圖在 Assets 裡的名字。還沒有圖時畫面用程式畫。
    public var imageName: String { "Decor-" + id }
}

extension Decor {
    public static let all: [Decor] = [
        Decor("G01", cost: 15), // 水草
        Decor("G02", cost: 15), // 石頭
        Decor("G03", cost: 20), // 貝殼
        Decor("G04", cost: 30), // 珊瑚
        Decor("G05", cost: 30), // 氣泡石
        Decor("G06", cost: 40), // 海帶林
        Decor("G07", cost: 50), // 沉船
        Decor("G08", cost: 60), // 燈塔
    ]

    /// 全部買齊要幾顆珍珠。
    public static let totalCost: Int = all.reduce(0) { $0 + $1.cost }

    public static func named(_ id: String) -> Decor? {
        all.first { $0.id == id }
    }
}
