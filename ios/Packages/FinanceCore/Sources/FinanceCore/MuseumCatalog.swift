import Foundation

// 經營水族館的目錄和數值：四種材料、魚、館、客人、價錢。
// 規則以 design/takeover-proto-1227/index.html（接手水族館試玩版）為準，MuseumGoldenTests 會逐步比對，
// 要調數字兩邊一起改。試玩版沒有的（三種客人、招牌缸、造景、搬缸、後三館）照 app 原本的。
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

/// 開一館、在那一館修一缸要多少。
public struct MuseumHall: Hashable, Sendable {
    /// 館要幾星才能開。
    public var stars: Int
    public var tickets: Int
    /// 在這一館修一缸要幾張門票。
    public var tankTickets: Int
}

/// 升到某一顆星要的條件。
public struct MuseumStarRule: Hashable, Sendable {
    /// 修好的缸幾個。
    public var tanks: Int
    /// 全館人氣（含稱號和裝修的加成，不含招牌缸對上客人多賣的）。
    public var popularity: Int
    /// 開館布置裝好幾樣。
    public var paid: Int
    /// 裝修做了幾項。
    public var refits: Int
}

/// 六樣都裝好才能做的三項加碼布置：新地毯、水母燈、海底大螢幕。順序就是畫面上的順序。
public enum MuseumRefit: String, Codable, CaseIterable, Sendable {
    case carpet, lamp, screen
}

/// 館的六塊，裝一樣亮一塊，照這個順序：招牌、門口的燈、售票口、大廳的窗、外牆、屋頂。
public enum MuseumPiece: Int, CaseIterable, Sendable {
    case sign, lamps, booth, windows, wall, roof
}

/// 可以升級的設施，全館各一座，0 到 3 級。順序就是畫面上的順序。
public enum MuseumFacility: String, Codable, CaseIterable, Sendable {
    /// 售票亭：升級後門票變多。
    case booth
    /// 過濾機房：升級後水電變少。三級對應後場的三款過濾設備。
    case filter
    /// 飼料間：升級後飼料變少。開始有開銷以後就能蓋。規則在 MuseumLate.swift，下面三樣也是。
    case pantry
    /// 導覽板：對上今天客人的那幾缸（招牌缸、導覽員帶去的）每一缸多賣的變多。開到第 3 館以後。
    case board
    /// 繁殖室：每隔幾個開館日生一隻小魚。開到第 5 館以後。
    case nursery
    /// 表演池：每週（週一到週日）第一個開館日是特展日，那天門票多賣一截。開到第 5 館以後。
    case pool
}

/// 每間館的空地上可以蓋的三種，一塊地只能蓋一種。順序就是畫面上的順序。
public enum MuseumLotKind: String, Codable, CaseIterable, Sendable {
    /// 紀念品店：賣貝殼做的紀念品。升級後每天賣更多。
    case gift
    /// 小吃部：賣海藻做的點心。升級後一份貨撐更久。
    case snack
    /// 休息區：不用貨。客人待更久，每間店多賣一點，門票也多一點。
    case lounge

    /// 這種店賣的貨是哪一種材料（自選材料也能當）。休息區不用貨，是 nil。
    public var goods: MuseumKind? {
        switch self {
        case .gift: return .shop
        case .snack: return .food
        case .lounge: return nil
        }
    }

    /// 是不是要進貨的店。
    public var isShop: Bool { goods != nil }
}

/// 四種員工，全館各一位，可以培訓到 3 級。順序就是畫面上的順序。規則在 MuseumStaff.swift。
public enum MuseumStaffKind: String, Codable, CaseIterable, Sendable {
    /// 售票員：開館那天幫忙把門票收進來，門票也多賣一點。
    case clerk
    /// 飼育員：飼料變少。
    case keeper
    /// 導覽員：今天的客人想看的缸，除了招牌缸再多帶幾個。
    case guide
    /// 採購員：開館那天店沒貨，從手上的材料補一份。
    case buyer
}

/// 專精的一級。
public struct MuseumSpecStep: Hashable, Sendable {
    public var tanks: Int
    public var percent: Int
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
    /// 倉庫那一箱材料，夠修一個缸。
    public var startFree = 6

    // 拿材料
    /// 一天的第 1、2、3 筆各給幾份，再多就沒有。
    public var perEntry = [2, 1, 1]
    public var noSpend = 4
    public var reconcile = 5
    public var monthClose = 10

    // 花材料和門票
    /// 幾份同一種換一份自選。
    public var swap = 3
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
        MuseumHall(stars: 1, tickets: 0, tankTickets: 10), // 淺海館
        MuseumHall(stars: 3, tickets: 300, tankTickets: 50), // 珊瑚館
        MuseumHall(stars: 4, tickets: 1000, tankTickets: 300), // 洄游館
        MuseumHall(stars: 5, tickets: 4000, tankTickets: 1000), // 夜行館
        MuseumHall(stars: 5, tickets: 9000, tankTickets: 2500), // 深海館
    ]
    /// 每一級有幾格。
    public var capacity = [4, 6, 8]
    /// 每一次升級要幾份材料。
    public var upgradeMaterials = [8, 14]
    /// 每一次升級要幾張門票，照這缸當初蓋在第幾館。
    public var upgradeTickets = [[50, 150, 400, 1000, 2000], [300, 600, 1500, 3500, 6000]]

    // 人氣（百分比用整數，免得小數誤差讓捨入差 1）
    public var mixPercent = 25
    /// 專精：全館同一種缸有幾個，全館門票多百分之幾。個數多的排前面。
    public var spec: [MuseumSpecStep] = [
        MuseumSpecStep(tanks: 5, percent: 20), MuseumSpecStep(tanks: 4, percent: 15),
        MuseumSpecStep(tanks: 3, percent: 10),
    ]
    /// 校外教學要看到幾種魚。
    public var schoolSpecies = 3

    // 開館布置、星等、裝修
    /// 開館布置六樣各要幾張門票，照裝的先後。沒有期限。
    public var pieceTickets = [30, 50, 80, 110, 150, 180]
    /// 升到 2、3、4、5 星各要什麼。
    public var stars = [
        MuseumStarRule(tanks: 3, popularity: 20, paid: 2, refits: 0),
        MuseumStarRule(tanks: 6, popularity: 100, paid: 4, refits: 0),
        MuseumStarRule(tanks: 9, popularity: 160, paid: 6, refits: 0),
        MuseumStarRule(tanks: 12, popularity: 320, paid: 6, refits: 3),
    ]
    /// 三項裝修各要幾張門票。
    public var refitTickets: [MuseumRefit: Int] = [.carpet: 200, .lamp: 400, .screen: 800]
    /// 每做一項裝修，全館門票多百分之幾。
    public var refitPercent = 5

    // 開銷（docs/經營成本與設施-規劃-2026-12-30.md）：開館那天才有，從那天的門票裡扣，最多扣到 0。
    /// 修好幾個缸起才開始算開銷。頭兩個缸是新手期，不算。
    public var costFromTanks = 3
    /// 水電：缸每一級算幾份（4、6、8 格）。
    public var powerUnits = [2, 3, 4]
    /// 水電：蓋在第幾館的缸，一份是十分之幾張門票。越後面的館越耗。
    public var powerHallTenths = [2, 12, 30, 40, 46]
    /// 設施每一級的效果，第 0 個是還沒升級。售票亭是門票多百分之幾，過濾機房是水電少百分之幾。
    /// 飼料間是飼料少百分之幾（飼育員省完剩下的再省）；導覽板是對上客人的那幾缸，多賣的那一份再多百分之幾；
    /// 繁殖室是生出大魚的機會百分之幾；表演池是特展日門票多百分之幾。
    public var facilityPercent: [MuseumFacility: [Int]] = [
        .booth: [0, 8, 16, 25],
        .filter: [0, 20, 35, 50],
        .pantry: [0, 20, 35, 50],
        .board: [0, 25, 50, 100],
        .nursery: [0, 10, 20, 30],
        .pool: [0, 50, 100, 150],
    ]
    /// 設施升到下一級要多少，照 1、2、3 級。材料哪一種都收。
    public var facilityPrice: [MuseumFacility: [MuseumPrice]] = [
        .booth: [
            MuseumPrice(materials: 6, tickets: 120), MuseumPrice(materials: 12, tickets: 900),
            MuseumPrice(materials: 20, tickets: 5000),
        ],
        .filter: [
            MuseumPrice(materials: 6, tickets: 60), MuseumPrice(materials: 12, tickets: 500),
            MuseumPrice(materials: 20, tickets: 3000),
        ],
        .pantry: [
            MuseumPrice(materials: 6, tickets: 60), MuseumPrice(materials: 12, tickets: 300),
            MuseumPrice(materials: 20, tickets: 1500),
        ],
        .board: [
            MuseumPrice(materials: 8, tickets: 400), MuseumPrice(materials: 14, tickets: 1800),
            MuseumPrice(materials: 20, tickets: 6000),
        ],
        .nursery: [
            MuseumPrice(materials: 10, tickets: 2000), MuseumPrice(materials: 16, tickets: 4500),
            MuseumPrice(materials: 24, tickets: 9000),
        ],
        .pool: [
            MuseumPrice(materials: 10, tickets: 3000), MuseumPrice(materials: 16, tickets: 7000),
            MuseumPrice(materials: 24, tickets: 14000),
        ],
    ]

    // 後面四樣設施（第四段，MuseumLate.swift）：飼料間、導覽板、繁殖室、表演池。
    /// 開到第幾館以後才能蓋。沒寫的不看館數（飼料間另外看有沒有開銷）。
    public var facilityFromHalls: [MuseumFacility: Int] = [.board: 3, .nursery: 5, .pool: 5]
    /// 「下一樣」那張卡只在這麼多個開館日內省得回門票價的時候才提飼料間。要升還是隨時能升。
    public var pantryPaybackDays = 50
    /// 繁殖室每隔幾個開館日生一隻，照 1、2、3 級。
    public var nurseryDays = [5, 4, 3]
    /// 繁殖室最多留幾隻還沒接走的小魚。滿了就先不生，接走了才繼續。
    public var nurseryRoom = 3
    /// 沒有在用了：特展日改成每週第一個開館日（MuseumIncome.isShowDay(_:state:days:)），不看星期幾。
    public var showWeekday = 6

    // 空地（第二段）：每間館一塊，蓋紀念品店、小吃部、休息區其中一樣，各 1 到 3 級。開始有開銷以後才能蓋。
    /// 在第幾館的空地上蓋要多少。材料哪一種都收。
    public var lotBuild = [
        MuseumPrice(materials: 4, tickets: 60), MuseumPrice(materials: 4, tickets: 200),
        MuseumPrice(materials: 4, tickets: 400), MuseumPrice(materials: 6, tickets: 800),
        MuseumPrice(materials: 6, tickets: 1500),
    ]
    /// 升到 2 級、3 級要多少，照空地在第幾館。三種都一樣價錢。
    public var lotUpgrade = [
        [
            MuseumPrice(materials: 4, tickets: 100), MuseumPrice(materials: 4, tickets: 250),
            MuseumPrice(materials: 6, tickets: 500), MuseumPrice(materials: 6, tickets: 1000),
            MuseumPrice(materials: 8, tickets: 2000),
        ],
        [
            MuseumPrice(materials: 6, tickets: 250), MuseumPrice(materials: 6, tickets: 600),
            MuseumPrice(materials: 8, tickets: 1200), MuseumPrice(materials: 8, tickets: 2400),
            MuseumPrice(materials: 10, tickets: 4500),
        ],
    ]
    /// 改蓋別種：付那塊地蓋的時候門票價的百分之幾，不收材料。等級留著，店裡剩的貨退回手上。
    public var lotChangePercent = 50
    /// 店有貨的那天，每 100 張門票多賣幾張，照 1、2、3 級。紀念品店升級是賣更多。
    public var shopPercent: [MuseumLotKind: [Int]] = [.gift: [6, 8, 10], .snack: [4, 4, 4]]
    /// 一份貨夠開張幾天，照 1、2、3 級。小吃部升級是一份撐更久。
    public var shopDays: [MuseumLotKind: [Int]] = [.gift: [1, 1, 1], .snack: [2, 3, 4]]
    /// 店裡最多放幾天份的貨，照 1、2、3 級。紀念品店是 6 份，小吃部是 4 份。
    public var shopRoom: [MuseumLotKind: [Int]] = [.gift: [6, 6, 6], .snack: [8, 12, 16]]
    /// 休息區讓每一間店多賣百分之幾，照 1、2、3 級。有幾間休息區就加幾次。
    public var loungeBoost = [5, 10, 15]
    /// 休息區自己讓門票多百分之幾，照 1、2、3 級。
    public var loungeOwn = [1, 2, 3]

    // 員工（第三段）：售票員、飼育員、導覽員、採購員，全館各一位，1 到 3 級。請人和培訓只收門票。
    /// 開到第幾館以後才能請人。
    public var staffFromHalls = 2
    /// 請一位要幾張門票。請走以後再請回來也是這個價錢，等級留著。
    public var staffHire: [MuseumStaffKind: Int] = [.clerk: 150, .keeper: 120, .guide: 200, .buyer: 100]
    /// 培訓到 2 級、3 級各要幾張門票。
    public var staffTrain: [MuseumStaffKind: [Int]] = [
        .clerk: [400, 1200], .keeper: [300, 1000], .guide: [500, 1500], .buyer: [200, 500],
    ]
    /// 每個開館日的薪水，照 1、2、3 級。排在飼料、水電後面扣，一樣扣到 0 為止。
    public var staffSalary: [MuseumStaffKind: [Int]] = [
        .clerk: [3, 5, 8], .keeper: [3, 5, 7], .guide: [3, 6, 9], .buyer: [2, 3, 4],
    ]
    /// 售票員讓門票多百分之幾，照 1、2、3 級。跟售票亭的百分比先加起來再算一次，不是乘兩次。
    public var clerkPercent = [4, 7, 10]
    /// 飼育員讓飼料少百分之幾，照 1、2、3 級。
    public var keeperPercent = [30, 50, 70]
    /// 導覽員在招牌缸以外，再多帶客人看幾個對得上的缸，照 1、2、3 級。
    public var guideTanks = [1, 2, 3]
    /// 採購員一個開館日最多顧幾間沒貨的店（一間補一份），照 1、2、3 級。
    public var buyerShops = [1, 3, 5]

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

    /// 一條魚一天吃多少飼料，單位是十分之一張門票。魚越大吃越多。
    public func feedTenths(of size: MuseumSize) -> Int {
        switch size {
        case .small: return 1
        case .medium: return 8
        case .large: return 20
        }
    }

    /// 這樣設施最高幾級。
    public func topLevel(of facility: MuseumFacility) -> Int { facilityPrice[facility]?.count ?? 0 }

    /// 這樣設施在這一級的效果是百分之幾。級數超出範圍照最高的算。
    public func percent(of facility: MuseumFacility, level: Int) -> Int {
        guard let steps = facilityPercent[facility], !steps.isEmpty else { return 0 }
        return steps[min(max(level, 0), steps.count - 1)]
    }

    /// 這樣設施要開到第幾館才能蓋。沒有限制是 1。
    public func fromHalls(of facility: MuseumFacility) -> Int { facilityFromHalls[facility] ?? 1 }

    /// 這一級的繁殖室每隔幾個開館日生一隻。0 級是 0。
    public func nurseryDays(level: Int) -> Int { level > 0 ? Self.step(nurseryDays, level) : 0 }

    /// 空地上蓋的最高幾級。蓋好是 1 級。
    public var lotTopLevel: Int { lotUpgrade.count + 1 }

    /// 這種店在這一級，有貨的那天每 100 張門票多賣幾張。休息區是 0。
    public func shopPercent(of kind: MuseumLotKind, level: Int) -> Int { Self.step(shopPercent[kind], level) }

    /// 這種店在這一級，一份貨夠開張幾天。休息區是 0。
    public func shopDays(of kind: MuseumLotKind, level: Int) -> Int { Self.step(shopDays[kind], level) }

    /// 這種店在這一級，最多放幾天份的貨。休息區是 0。
    public func shopRoom(of kind: MuseumLotKind, level: Int) -> Int { Self.step(shopRoom[kind], level) }

    /// 這一級的休息區讓每一間店多賣百分之幾。
    public func loungeBoost(level: Int) -> Int { Self.step(loungeBoost, level) }

    /// 這一級的休息區自己讓門票多百分之幾。
    public func loungeOwn(level: Int) -> Int { Self.step(loungeOwn, level) }

    /// 員工最高幾級。請來是 1 級。
    public var staffTopLevel: Int { (staffTrain.values.map(\.count).max() ?? 0) + 1 }

    /// 這種員工在這一級，一個開館日的薪水。0 級（沒請）是 0。
    public func salary(of kind: MuseumStaffKind, level: Int) -> Int {
        level > 0 ? Self.step(staffSalary[kind], level) : 0
    }

    /// 這一級的售票員讓門票多百分之幾。0 級是 0。
    public func clerkPercent(level: Int) -> Int { level > 0 ? Self.step(clerkPercent, level) : 0 }

    /// 這一級的飼育員讓飼料少百分之幾。0 級是 0。
    public func keeperPercent(level: Int) -> Int { level > 0 ? Self.step(keeperPercent, level) : 0 }

    /// 這一級的導覽員多帶幾個缸。0 級是 0。
    public func guideTanks(level: Int) -> Int { level > 0 ? Self.step(guideTanks, level) : 0 }

    /// 這一級的採購員一天顧幾間店。0 級是 0。
    public func buyerShops(level: Int) -> Int { level > 0 ? Self.step(buyerShops, level) : 0 }

    /// 照 1、2、3 級排的表裡拿這一級的。級數超出範圍照最近的算，沒有表是 0。
    private static func step(_ steps: [Int]?, _ level: Int) -> Int {
        guard let steps, !steps.isEmpty else { return 0 }
        return steps[min(max(level, 1), steps.count) - 1]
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
