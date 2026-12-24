import Foundation

// 經營水族館的目錄和數值：四種材料、魚、館、客人、價錢。
// 規則以 design/aquarium/museum-app/rules.js 為準，MuseumGoldenTests 會逐步比對，要調數字兩邊一起改。
// 給人看的名字不放這裡，用代號到 App 的 Words 取。

/// 四種缸，也是四種材料：海藻林（海藻）、岩礁（礁石）、珊瑚礁（珊瑚）、沙地（貝殼）。
/// 順序有意義：材料一樣多時，先拿排前面的。
public enum MuseumKind: String, Codable, CaseIterable, Sendable {
    case food, ride, fun, shop

    /// 內建分類的大組對到哪一種。住家、身體、收入和其他全部是 nil（自選）。
    public init?(group: String) {
        switch group {
        case "吃喝": self = .food
        case "交通": self = .ride
        case "玩樂": self = .fun
        case "購物": self = .shop
        default: return nil
        }
    }
}

/// 魚的大小，數字就是占幾格。
public enum MuseumSize: Int, CaseIterable, Sendable {
    case small = 1, medium, large

    public var slots: Int { rawValue }
}

/// 可以放進館裡的一種魚。
public struct MuseumFish: Identifiable, Hashable, Sendable {
    /// 去哪裡買得到。收起來那區已經有的，不管哪一種都可以直接放。
    public enum Source: Hashable, Sendable {
        case shop
        /// 開了最後一館（深海館）才買得到。
        case lastHall
        /// 記帳小魚：遇到過才買得到。
        case met
    }

    /// 圖鑑的魚沿用 Fish 的代號；記帳小魚是 s 加分類編號（s101 是早餐那一種）。
    public let id: String
    /// 喜歡哪一種缸。nil 是沒有偏好：照算人氣，不算「喜歡這裡」。
    public let home: MuseumKind?
    public let size: MuseumSize
    public let source: Source

    init(_ id: String, _ home: MuseumKind?, _ size: MuseumSize, _ source: Source = .shop) {
        self.id = id
        self.home = home
        self.size = size
        self.source = source
    }
}

extension MuseumFish {
    /// 圖鑑 21 種。前 16 種跟 rules.js 的順序一樣，後 5 種是 app 才有的。
    public static let all: [MuseumFish] = [
        MuseumFish("D01", .food, .small), // 孔雀魚
        MuseumFish("D02", .food, .small), // 小丑魚
        MuseumFish("V01", .food, .medium), // 河豚
        MuseumFish("D04", .food, .large), // 海龜
        MuseumFish("D10", .ride, .small), // 雀鯛
        MuseumFish("D05", .ride, .small), // 清潔蝦
        MuseumFish("D12", .ride, .medium), // 飛魚
        MuseumFish("V03", .ride, .large), // 翻車魚
        MuseumFish("V02", .fun, .small), // 海馬
        MuseumFish("D03", .fun, .small), // 蝴蝶魚
        MuseumFish("D06", .fun, .medium), // 鸚哥魚
        MuseumFish("D11", .fun, .large), // 獅子魚
        MuseumFish("F03", .shop, .small), // 海星
        MuseumFish("F02", .shop, .small), // 寄居蟹
        MuseumFish("D08", .shop, .medium), // 藍倒吊
        MuseumFish("D07", .shop, .large), // 魟魚
        MuseumFish("D09", .fun, .medium), // 神仙魚
        MuseumFish("F01", .fun, .small), // 海葵
        MuseumFish("S01", .ride, .small, .lastHall), // 燈籠魚
        MuseumFish("S02", .ride, .medium, .lastHall), // 鮟鱇魚
        MuseumFish("S03", .ride, .large, .lastHall), // 皇帶魚
    ]

    /// 記帳小魚：每個內建支出分類一種，共 67 種。
    public static let little: [MuseumFish] = Categories.of(.expense).compactMap { category -> MuseumFish? in
        guard let id = littleID(of: category) else { return nil }
        return MuseumFish(id, MuseumKind(group: category.group), .small, .met)
    }

    /// 這個分類的記帳小魚代號。收入、自己新增的分類沒有。
    public static func littleID(of category: TxCategory) -> String? {
        guard category.kind == .expense, let number = category.number else { return nil }
        return "s\(number)"
    }

    /// 用代號找。不認得的（例如比這一版新的存檔）回傳 nil。
    public static func named(_ id: String) -> MuseumFish? { byID[id] }

    private static let byID = Dictionary(uniqueKeysWithValues: (all + little).map { ($0.id, $0) })
}

extension Decor {
    /// 沉船的代號。約會的人只看這一種，存檔也另外放（MuseumTank.hasShip、MuseumState.freeShips）。
    public static let shipID = "G07"
}

/// 今天來哪一種客人，想看什麼樣的缸。順序就是 rules.js 的順序。
public enum MuseumGuest: String, CaseIterable, Sendable {
    /// 校外教學：一缸裡種類多。
    case school = "class"
    /// 攝影社：有大魚的缸。
    case photo
    /// 約會的人：有沉船的缸。
    case date
}

/// 開一館、在那一館蓋一缸要多少。
public struct MuseumHall: Hashable, Sendable {
    public var materials: Int
    public var tickets: Int
    /// 在這一館蓋一缸要幾張門票。
    public var tankTickets: Int
}

/// 要付多少。
public struct MuseumPrice: Hashable, Sendable {
    public let materials: Int
    public let tickets: Int
}

/// 經營水族館的數值，要調改這裡就好。
public struct MuseumParams: Hashable, Sendable {
    // 開館時送的
    public var startTickets = 20
    public var startFood = 4
    public var startFree = 2

    // 拿材料
    /// 一天的第 1、2、3 筆各給幾份，再多就沒有。
    public var perEntry = [2, 1, 1]
    public var noSpend = 4
    public var reconcile = 5
    public var monthClose = 10

    // 花材料和門票
    /// 幾份別種換一份。
    public var swap = 2
    public var tankMaterials = 6
    public var shipTickets = 60
    /// 沉船以外的造景各要幾張門票（Decor.id）。沉船看 shipTickets。
    public var decorTickets: [String: Int] = [
        "G01": 18, // 水草
        "G02": 18, // 石頭
        "G03": 24, // 貝殼
        "G04": 36, // 珊瑚
        "G05": 36, // 氣泡石
        "G06": 48, // 海帶林
        "G08": 72, // 燈塔
    ]
    public var sitesPerHall = 6
    public var halls = [
        MuseumHall(materials: 0, tickets: 0, tankTickets: 10), // 淺海館
        MuseumHall(materials: 20, tickets: 150, tankTickets: 50), // 珊瑚館
        MuseumHall(materials: 30, tickets: 1000, tankTickets: 300), // 洄游館
        MuseumHall(materials: 40, tickets: 4000, tankTickets: 1000), // 夜行館
        MuseumHall(materials: 50, tickets: 9000, tankTickets: 2500), // 深海館
    ]
    /// 每一級有幾格。
    public var capacity = [4, 6, 8]
    /// 每一次升級要幾份材料。
    public var upgradeMaterials = [8, 14]
    /// 每一次升級要幾張門票，照這缸當初蓋在第幾館。
    public var upgradeTickets = [[50, 150, 400, 1000, 2000], [300, 600, 1500, 3500, 6000]]

    // 人氣（百分比用整數，免得小數誤差讓捨入差 1）
    public var mixPercent = 25
    public var differentPercent = 10
    public var samePercent = -20
    /// 校外教學要看到幾種魚。
    public var schoolSpecies = 3

    /// 舊玩家一顆珍珠換幾張門票。
    public var ticketsPerPearl = 1

    public init() {}

    public static let standard = MuseumParams()

    /// 一條魚多少人氣。
    public func popularity(of size: MuseumSize) -> Int {
        switch size {
        case .small: return 2
        case .medium: return 5
        case .large: return 9
        }
    }

    /// 買一條要幾張門票。
    public func tickets(for size: MuseumSize) -> Int {
        switch size {
        case .small: return 10
        case .medium: return 80
        case .large: return 300
        }
    }
}
