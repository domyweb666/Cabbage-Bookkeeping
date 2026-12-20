import Foundation

// 水族館的兩張目錄表：魚（圖鑑 18 種）和造景（8 種）。
// 代號定了就不改（存檔、字串、之後的圖檔都用它）。條件和價錢是初版，要調只改這兩張表。
// 稀有度只等於條件難度：沒有機率、沒有抽卡。

/// 圖鑑裡的一種魚。
public struct Fish: Identifiable, Hashable, Sendable {
    /// 住在哪一種缸。
    public enum Tank: String, CaseIterable, Sendable {
        /// 日常缸：第一天就有。
        case daily
        /// 固定缸。
        case fixed
        /// 儲蓄深海。
        case deep
    }

    /// 遇到的條件看哪一個數字（AquariumSnapshot 裡的哪一欄）。
    public enum Metric: String, Sendable {
        case records, recordDays, reconciliations, calmMonths, movesInMonth, monthsClosed, catchUps
        case fixedItems, fixedEnded, fixedShareDrops
        case deepest
    }

    /// 代號：D 日常、F 固定、S 深海。
    public let id: String
    public let tank: Tank
    public let metric: Metric
    /// 數到這麼多就遇到。
    public let goal: Int
    /// 孵化要幾份飼料。
    public let cost: Int

    init(_ id: String, _ tank: Tank, _ metric: Metric, goal: Int = 1, cost: Int) {
        self.id = id
        self.tank = tank
        self.metric = metric
        self.goal = goal
        self.cost = cost
    }

    /// 魚的圖在 Assets 裡的名字。還沒有圖時畫面用程式畫。
    public var imageName: String { "Fish-" + id }

    /// 累積型：還沒遇到時可以寫「4／7」。
    public var isCumulative: Bool { goal > 1 }

    /// 要先打開哪一個缸才能孵。日常缸的魚不用。
    public var special: SpecialTank? {
        switch tank {
        case .daily: return nil
        case .fixed: return .fixed
        case .deep: return .deep
        }
    }
}

extension Fish {
    public static let all: [Fish] = [
        // 日常缸
        Fish("D01", .daily, .records, cost: 5), // 孔雀魚：記下第一筆
        Fish("D02", .daily, .recordDays, goal: 7, cost: 10), // 小丑魚：有記帳的日子累計 7 天
        Fish("D03", .daily, .recordDays, goal: 30, cost: 20), // 蝴蝶魚：累計 30 天
        Fish("D04", .daily, .recordDays, goal: 100, cost: 30), // 海龜：累計 100 天
        Fish("D05", .daily, .reconciliations, cost: 10), // 清潔蝦：第一次對帳
        Fish("D06", .daily, .reconciliations, goal: 4, cost: 20), // 鸚哥魚：對帳 4 次
        Fish("D07", .daily, .reconciliations, goal: 12, cost: 30), // 魟魚：對帳 12 次
        Fish("D08", .daily, .calmMonths, cost: 25), // 藍倒吊：有一個對過帳的月份，日常缸一缸都沒滿出來
        Fish("D09", .daily, .movesInMonth, goal: 3, cost: 20), // 神仙魚：一個月裡調缸 3 次
        Fish("D10", .daily, .monthsClosed, cost: 15), // 雀鯛：月結 1 次
        Fish("D11", .daily, .monthsClosed, goal: 3, cost: 30), // 獅子魚：月結 3 次
        Fish("D12", .daily, .catchUps, goal: 3, cost: 15), // 飛魚：回頭補記過 3 筆以前的帳
        // 固定缸
        Fish("F01", .fixed, .fixedItems, cost: 10), // 海葵：設了第一項固定支出
        Fish("F02", .fixed, .fixedEnded, cost: 20), // 寄居蟹：停掉一項固定支出
        Fish("F03", .fixed, .fixedShareDrops, cost: 30), // 海星：有一個月固定支出佔收入的比例比前一個月低
        // 儲蓄深海
        Fish("S01", .deep, .deepest, goal: 25, cost: 20), // 燈籠魚：深海到過 25%
        Fish("S02", .deep, .deepest, goal: 50, cost: 30), // 鮟鱇魚：到過 50%
        Fish("S03", .deep, .deepest, goal: 100, cost: 40), // 皇帶魚：到過 100%
    ]

    /// 全部孵完要幾份飼料。
    public static let totalCost: Int = all.reduce(0) { $0 + $1.cost }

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
