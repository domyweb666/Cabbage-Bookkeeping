import Foundation

// 經營水族館的存檔（docs/經營水族館規劃-2026-12-23.md、docs/接手水族館-實作計畫-2026-12-27.md）。
// 從一間空的水族館開始：記帳拿材料，材料布置缸，客人買票，門票買魚、裝開館布置、開新館。
// 花了多少錢沒有任何一條規則會用到。
// Museum 開頭的檔不碰存檔的讀寫和畫面：
//   MuseumCatalog 目錄和數值、MuseumRules 材料與花用、MuseumIncome 人氣與門票、MuseumUpgrade 舊玩家轉換、
//   MuseumTakeover 開館布置、星等、裝修、開場信，MuseumDayLog 每天拿到什麼、MuseumGoal 下一個目標，
//   MuseumCosts 飼料、水電和結算單，MuseumFacility 售票亭和過濾機房，MuseumLots 空地上的店和休息區，
//   MuseumStaff 四種員工、薪水和培訓，MuseumLate 飼料間、導覽板、繁殖室、表演池。
// 欄位在套件外只能讀，要改一律走規則，缸位的數目才不會跟館數對不上。

/// 四種材料各有幾份。
public struct MuseumMats: Codable, Hashable, Sendable {
    public internal(set) var food: Int
    public internal(set) var ride: Int
    public internal(set) var fun: Int
    public internal(set) var shop: Int

    public init(food: Int = 0, ride: Int = 0, fun: Int = 0, shop: Int = 0) {
        self.food = food
        self.ride = ride
        self.fun = fun
        self.shop = shop
    }

    private enum CodingKeys: String, CodingKey {
        case food, ride, fun, shop
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        food = box.amount(.food)
        ride = box.amount(.ride)
        fun = box.amount(.fun)
        shop = box.amount(.shop)
    }

    public internal(set) subscript(kind: MuseumKind) -> Int {
        get {
            switch kind {
            case .food: return food
            case .ride: return ride
            case .fun: return fun
            case .shop: return shop
            }
        }
        set {
            switch kind {
            case .food: food = newValue
            case .ride: ride = newValue
            case .fun: fun = newValue
            case .shop: shop = newValue
            }
        }
    }

    public var total: Int { food + ride + fun + shop }
}

/// 一個魚缸。
public struct MuseumTank: Codable, Hashable, Sendable {
    public let kind: MuseumKind
    /// 當初蓋在第幾館（0 是淺海館）。升級價看這個，搬家不變。
    public let hall: Int
    /// 升級過幾次，0 到 2。
    public internal(set) var level: Int
    /// 住在裡面的魚（MuseumFish.id），可以重複。
    public internal(set) var fish: [String]
    public internal(set) var hasShip: Bool
    /// 沉船以外的造景（Decor.id），照放的先後，第幾個就擺第幾個位置。同一種只有一個。
    public internal(set) var decor: [String]
    /// 還沒收的門票。
    public internal(set) var due: Int

    init(kind: MuseumKind, hall: Int, fish: [String] = []) {
        self.kind = kind
        self.hall = hall
        level = 0
        self.fish = fish
        hasShip = false
        decor = []
        due = 0
    }

    private enum CodingKeys: String, CodingKey {
        case kind, hall, level, fish, hasShip, decor, due
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let params = MuseumParams.standard
        // 種類讀不懂時當海藻林：整缸丟掉的話，裡面的魚和升級也會不見。
        kind = box.value(.kind) ?? .food
        hall = min(box.amount(.hall), params.halls.count - 1)
        level = min(box.amount(.level), params.capacity.count - 1)
        fish = box.list(.fish) ?? []
        hasShip = box.value(.hasShip) ?? false
        decor = []
        due = box.amount(.due)
        // 不認得的、重複的、放不下的都丟掉，畫面只有那幾個位置。
        for id in box.list(.decor) ?? [] {
            guard params.decorTickets[id] != nil, !decor.contains(id),
                  MuseumRules.decorUsed(self) < MuseumRules.decorRoom(self) else { continue }
            decor.append(id)
        }
    }
}

/// 一塊空地上蓋的東西：紀念品店、小吃部或休息區。
public struct MuseumLot: Codable, Hashable, Sendable {
    public internal(set) var kind: MuseumLotKind
    /// 幾級，1 到 3。蓋好是 1 級，改蓋別種不會變。
    public internal(set) var level: Int
    /// 店裡的貨還夠開張幾天。休息區一直是 0。貨不會壞，休館、沒人補都留著。
    public internal(set) var stock: Int

    init(kind: MuseumLotKind, level: Int = 1, stock: Int = 0) {
        self.kind = kind
        self.level = level
        self.stock = stock
    }

    private enum CodingKeys: String, CodingKey {
        case kind, level, stock
    }

    /// 種類讀不懂就整塊當還沒蓋（丟出去，外面接成 nil）。等級和貨夾在範圍裡。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let params = MuseumParams.standard
        kind = try box.decode(MuseumLotKind.self, forKey: .kind)
        level = min(max(box.amount(.level, 1), 1), params.lotTopLevel)
        stock = kind.isShop ? min(box.amount(.stock), params.shopRoom(of: kind, level: level)) : 0
    }
}

/// 一位員工：幾級、現在有沒有在館裡。
public struct MuseumStaff: Codable, Hashable, Sendable {
    /// 幾級，0 到 3。0 是從來沒請過；請來是 1 級，請走以後等級留著。
    public internal(set) var level: Int
    /// 現在有沒有請。請走了是 false，沒有效果也不用付薪水。
    public internal(set) var isHired: Bool

    init(level: Int = 0, isHired: Bool = false) {
        self.level = level
        self.isHired = isHired
    }

    private enum CodingKeys: String, CodingKey {
        case level, isHired
    }

    /// 等級夾在範圍裡；0 級的不會是在職。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        level = min(box.amount(.level), MuseumParams.standard.staffTopLevel)
        isHired = level > 0 && (box.value(.isHired) ?? false)
    }

    /// 現在上班的等級：沒請、請走了都是 0。效果和薪水都看這個。
    public var duty: Int { isHired ? level : 0 }
}

/// 四位員工。全館共用，每種最多一位。
public struct MuseumCrew: Codable, Hashable, Sendable {
    public internal(set) var clerk: MuseumStaff
    public internal(set) var keeper: MuseumStaff
    public internal(set) var guide: MuseumStaff
    public internal(set) var buyer: MuseumStaff

    init() {
        clerk = MuseumStaff()
        keeper = MuseumStaff()
        guide = MuseumStaff()
        buyer = MuseumStaff()
    }

    private enum CodingKeys: String, CodingKey {
        case clerk, keeper, guide, buyer
    }

    /// 少一位、壞一位都只當那一位沒請。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        clerk = box.value(.clerk) ?? MuseumStaff()
        keeper = box.value(.keeper) ?? MuseumStaff()
        guide = box.value(.guide) ?? MuseumStaff()
        buyer = box.value(.buyer) ?? MuseumStaff()
    }

    public internal(set) subscript(kind: MuseumStaffKind) -> MuseumStaff {
        get {
            switch kind {
            case .clerk: return clerk
            case .keeper: return keeper
            case .guide: return guide
            case .buyer: return buyer
            }
        }
        set {
            switch kind {
            case .clerk: clerk = newValue
            case .keeper: keeper = newValue
            case .guide: guide = newValue
            case .buyer: buyer = newValue
            }
        }
    }
}

/// 還沒換日的那一天做了什麼。拿過材料或按過「今天沒花錢」才會有。
public struct MuseumDay: Codable, Hashable, Sendable {
    /// yyyy-MM-dd
    public let day: String
    /// 已經因為第幾筆發過材料。只增不減，刪掉再記也不會多發。
    public internal(set) var credited: Int
    /// 按過「今天沒花錢」。
    public internal(set) var noSpend: Bool

    init(day: String, credited: Int = 0, noSpend: Bool = false) {
        self.day = day
        self.credited = credited
        self.noSpend = noSpend
    }

    private enum CodingKeys: String, CodingKey {
        case day, credited, noSpend
    }

    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        day = try box.decode(String.self, forKey: .day)
        credited = box.amount(.credited)
        noSpend = box.value(.noSpend) ?? false
    }

    /// 這天算不算有記帳。
    public var isRecorded: Bool { credited > 0 || noSpend }
}

/// 經營水族館的進度，全 app 一份。
public struct MuseumState: Codable, Hashable, Sendable {
    /// 2：接手水族館（開館布置、星等、裝修）。第 1 版的存檔由 MuseumTakeover.adopt 補上。
    public static let currentSchema = 2

    /// 開館那天（舊玩家是轉換那天）。頭兩天固定來校外教學。
    public internal(set) var openedOn: String?
    public internal(set) var mats: MuseumMats
    /// 自選材料幾份，付的時候可以當任何一種。
    public internal(set) var free: Int
    public internal(set) var tickets: Int
    /// 開了幾個館，1 到 5。
    public internal(set) var halls: Int {
        // 每間館一塊空地，館數變了空地跟著補齊。
        didSet { lots = Self.fitted(lots, halls: halls) }
    }
    /// 全部缸位，一館 6 個接著排，壞掉還沒修的是 nil。數目一定等於 halls × 6。
    public internal(set) var sites: [MuseumTank?]
    /// 收起來的魚，可以重複。放回缸裡不用門票。
    public internal(set) var store: [String]
    /// 招牌缸在第幾個缸位。
    public internal(set) var star: Int
    /// 還沒換日的那一天。nil 是最近沒有等著結算的。
    public internal(set) var today: MuseumDay?
    /// 最後一個結算過的日子。這天和以前的都不再給，時鐘倒退也拿不到第二次。
    public internal(set) var lastDay: String?
    /// 最後一次拿對帳材料那一週的週一。
    public internal(set) var lastReconcileWeek: String?
    /// 拿過月結材料的月份（yyyy-MM）。
    public internal(set) var closedMonths: [String]
    /// 以前用珍珠買過的造景（Decor.id）。
    public internal(set) var decor: [String]
    /// 收著沒放的造景各有幾個，沉船以外。放回缸裡不用門票，用完那一種就不留在裡面。
    public internal(set) var decorStock: [String: Int]
    /// 還可以免費放幾艘沉船。
    public internal(set) var freeShips: Int
    /// 存錢存到、送過魚的目標（SavingsGoal.id）。同一個目標只送一次，見 MuseumSavings.swift。
    public internal(set) var gifted: [String]
    /// 每天拿到什麼，日子早的在前，一天最多一筆。有這一欄之前的日子沒有，見 MuseumDayLog.swift。
    public internal(set) var log: [MuseumDayLog]
    /// 開始那天。舊玩家是更新後第一次打開的那天。nil 是還沒補上（MuseumTakeover.adopt）。
    public internal(set) var takeoverOn: String?
    /// 開館布置裝好幾樣。
    public internal(set) var paid: Int
    /// 做好的裝修，照做的先後。
    public internal(set) var refits: [MuseumRefit]
    /// 稱號和裝修多賣的門票，還沒收的。跟缸裡的一起收。
    public internal(set) var extraDue: Int
    /// 更新前就在玩的人：不看開場的卡，看一則簡短說明。
    public internal(set) var isVeteran: Bool
    /// 開場的信（或舊玩家的說明）看過了。
    public internal(set) var introSeen: Bool
    /// 慶祝過的最高星等。星等掉下去再升回來不會再慶祝一次。
    public internal(set) var starsSeen: Int
    /// 售票亭幾級，0 到 3。有這一欄之前的存檔是 0。
    public internal(set) var boothLevel: Int
    /// 過濾機房幾級，0 到 3。有這一欄之前的存檔是 0。
    public internal(set) var filterLevel: Int
    /// 每間館的空地上蓋了什麼，照館的順序，還沒蓋是 nil。數目一定等於 halls。有這一欄之前的存檔都是還沒蓋。
    public internal(set) var lots: [MuseumLot?]
    /// 四位員工各幾級、有沒有請。有這一欄之前的存檔是都沒請。
    public internal(set) var staff: MuseumCrew
    /// 飼料間幾級，0 到 3。這一欄和下面六欄，有它們之前的存檔都是 0、空的（都還沒蓋）。
    public internal(set) var pantryLevel: Int
    /// 導覽板幾級，0 到 3。
    public internal(set) var boardLevel: Int
    /// 繁殖室幾級，0 到 3。
    public internal(set) var nurseryLevel: Int
    /// 表演池幾級，0 到 3。
    public internal(set) var poolLevel: Int
    /// 繁殖室裡還沒接走的小魚（MuseumFish.id），照生的先後。最多 MuseumParams.nurseryRoom 隻。
    public internal(set) var babies: [String]
    /// 離上一次生小魚過了幾個開館日。到了該生的天數、繁殖室又滿了，就停在那裡等。
    public internal(set) var breedDays: Int
    /// 繁殖室一共生過幾隻。下一隻是哪一種魚照這個數字算，重跑幾次都一樣。
    public internal(set) var bornCount: Int
    /// 最後一次有開館的那一週的週一。那一週的第一個開館日（特展日）已經過了，同一週不會再有第二場。
    /// 有沒有表演池都會記。nil 是還沒記過（舊存檔也是），下一個開館日就算那一週的第一個。
    public internal(set) var showWeek: String?
    public internal(set) var schemaVersion: Int

    /// 剛開始：一缸海藻林和兩條小魚，其他缸位都是壞的。
    public init(openedOn day: String? = nil, params: MuseumParams = .standard) {
        openedOn = day
        takeoverOn = day
        paid = 0
        refits = []
        extraDue = 0
        isVeteran = false
        introSeen = false
        starsSeen = 1
        boothLevel = 0
        filterLevel = 0
        lots = [nil]
        staff = MuseumCrew()
        pantryLevel = 0
        boardLevel = 0
        nurseryLevel = 0
        poolLevel = 0
        babies = []
        breedDays = 0
        bornCount = 0
        showWeek = nil
        mats = MuseumMats()
        free = params.startFree
        tickets = params.startTickets
        halls = 1
        sites = Array(repeating: nil, count: params.sitesPerHall)
        sites[0] = MuseumTank(kind: .food, hall: 0, fish: ["D02", "D01"])
        store = []
        star = 0
        today = nil
        lastDay = nil
        lastReconcileWeek = nil
        closedMonths = []
        decor = []
        decorStock = [:]
        freeShips = 0
        gifted = []
        log = []
        schemaVersion = Self.currentSchema
    }

    private enum CodingKeys: String, CodingKey {
        case openedOn, mats, free, tickets, halls, sites, store, star, today, lastDay, lastReconcileWeek
        case closedMonths, decor, decorStock, freeShips, gifted, log, schemaVersion
        case takeoverOn, paid, refits, extraDue, isVeteran, introSeen, starsSeen
        case boothLevel, filterLevel, lots, staff
        case pantryLevel, boardLevel, nurseryLevel, poolLevel, babies, breedDays, bornCount, showWeek
    }

    /// 每一欄都是「讀得懂就用，不然用初值」：少一欄、壞一欄都只影響那一欄。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        let params = MuseumParams.standard
        let fresh = MuseumState()
        openedOn = Self.validDay(box.value(.openedOn))
        mats = box.value(.mats) ?? fresh.mats
        free = box.amount(.free, fresh.free)
        tickets = box.amount(.tickets, fresh.tickets)

        // 館數和缸位要對得起來：館數壞了照缸位算，缸位少了補空的。
        let loose: [LooseItem<MuseumTank>?]? = box.value(.sites)
        var read: [MuseumTank?] = loose.map { items in items.map { $0?.value } } ?? fresh.sites
        let size = params.sitesPerHall
        let most = params.halls.count
        read = Array(read.prefix(most * size))
        let opened = min(most, max(box.amount(.halls, 1), 1, (read.count + size - 1) / size))
        read += Array(repeating: nil, count: opened * size - read.count)
        halls = opened
        sites = read
        let sign = box.amount(.star)
        star = sign < read.count ? sign : 0

        store = box.list(.store) ?? []
        // 壞掉的日期如果留著，字串比大小可能永遠比今天大，之後就再也拿不到材料。
        let current: MuseumDay? = box.value(.today)
        today = Self.validDay(current?.day) == nil ? nil : current
        lastDay = Self.validDay(box.value(.lastDay))
        lastReconcileWeek = Self.validDay(box.value(.lastReconcileWeek))
        closedMonths = box.list(.closedMonths) ?? []
        let bought = box.list(.decor) ?? []
        decor = bought
        // 舊存檔沒有這一格：以前買過的，每種可以免費放一次。
        let stock: [String: LooseItem<Int>?]? = box.value(.decorStock)
        decorStock = stock.map { Self.validStock($0.compactMapValues { $0?.value }) } ?? Self.stock(from: bought)
        freeShips = box.amount(.freeShips)
        gifted = box.list(.gifted) ?? []
        let logs: [LooseItem<MuseumDayLog>?]? = box.value(.log)
        log = MuseumDayLog.tidy((logs ?? []).compactMap { $0?.value }.filter { Self.validDay($0.day) != nil })
        schemaVersion = box.value(.schemaVersion) ?? Self.currentSchema

        takeoverOn = Self.validDay(box.value(.takeoverOn))
        paid = min(box.amount(.paid), params.pieceTickets.count)
        var done: [MuseumRefit] = []
        for name in box.list(.refits) ?? [] {
            guard let refit = MuseumRefit(rawValue: name), !done.contains(refit) else { continue }
            done.append(refit)
        }
        refits = done
        extraDue = box.amount(.extraDue)
        isVeteran = box.value(.isVeteran) ?? false
        introSeen = box.value(.introSeen) ?? false
        starsSeen = min(max(box.amount(.starsSeen, 1), 1), params.stars.count + 1)
        // 舊存檔沒有這兩欄：設施都還沒升級。不用換版本號，少了就是 0。
        boothLevel = min(box.amount(.boothLevel), params.topLevel(of: .booth))
        filterLevel = min(box.amount(.filterLevel), params.topLevel(of: .filter))
        // 舊存檔沒有空地：每間館都還沒蓋。壞掉的那一塊也當還沒蓋。
        let plots: [LooseItem<MuseumLot>?]? = box.value(.lots)
        lots = Self.fitted((plots ?? []).map { $0?.value }, halls: opened)
        // 舊存檔沒有員工：都沒請。
        staff = box.value(.staff) ?? MuseumCrew()
        // 舊存檔沒有後面四樣設施：都還沒蓋，繁殖室是空的。
        pantryLevel = min(box.amount(.pantryLevel), params.topLevel(of: .pantry))
        boardLevel = min(box.amount(.boardLevel), params.topLevel(of: .board))
        nurseryLevel = min(box.amount(.nurseryLevel), params.topLevel(of: .nursery))
        poolLevel = min(box.amount(.poolLevel), params.topLevel(of: .pool))
        // 沒蓋繁殖室不會有小魚；多出來的不留。這一版不認得的魚照留，之後更新 app 就認得了。
        babies = nurseryLevel > 0 ? Array((box.list(.babies) ?? []).prefix(params.nurseryRoom)) : []
        breedDays = min(box.amount(.breedDays), params.nurseryDays(level: nurseryLevel))
        bornCount = box.amount(.bornCount)
        showWeek = Self.validDay(box.value(.showWeek))
    }

    /// 空地的數目對齊館數：少了補還沒蓋的，多了丟掉。
    private static func fitted(_ lots: [MuseumLot?], halls: Int) -> [MuseumLot?] {
        let count = max(halls, 0)
        return Array(lots.prefix(count)) + Array(repeating: nil, count: max(0, count - lots.count))
    }

    /// 以前買過的造景，每種收著一個。沉船另外算在 freeShips。
    static func stock(from bought: [String]) -> [String: Int] {
        validStock(Dictionary(bought.map { ($0, 1) }, uniquingKeysWith: { first, _ in first }))
    }

    /// 不認得的代號、0 個的都不留。
    private static func validStock(_ stock: [String: Int]) -> [String: Int] {
        stock.filter { MuseumParams.standard.decorTickets[$0.key] != nil && $0.value > 0 }
            .mapValues(MuseumLimit.clamp)
    }

    private static func validDay(_ text: String?) -> String? {
        guard let text, Days.taipei.date(of: text) != nil else { return nil }
        return text
    }
}

extension MuseumState {
    /// 手上全部材料，含自選。
    public var materials: Int { mats.total + free }

    /// 這個缸位的缸。沒蓋、超出範圍都是 nil。
    public func tank(at site: Int) -> MuseumTank? {
        sites.indices.contains(site) ? sites[site] : nil
    }

    /// 還沒收的門票，全部加起來，含稱號和裝修多賣的。
    public var due: Int { sites.reduce(extraDue) { $0 + ($1?.due ?? 0) } }

    /// 修好的缸有幾個。
    public var tankCount: Int { sites.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }

    /// 這間館的空地上蓋的。還沒蓋、館還沒開都是 nil。
    public func lot(at hall: Int) -> MuseumLot? {
        lots.indices.contains(hall) ? lots[hall] : nil
    }

    /// 這種員工現在上班的等級：沒請、請走了都是 0。
    public func duty(of kind: MuseumStaffKind) -> Int { staff[kind].duty }

    /// 這樣設施現在幾級。
    public func level(of facility: MuseumFacility) -> Int {
        switch facility {
        case .booth: return boothLevel
        case .filter: return filterLevel
        case .pantry: return pantryLevel
        case .board: return boardLevel
        case .nursery: return nurseryLevel
        case .pool: return poolLevel
        }
    }
}

// MARK: - 容錯讀檔

/// 陣列裡壞掉的那一個變成 nil，不拖累其他的。
private struct LooseItem<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// 存檔裡的數量最多這麼多。壞掉的超大數字再加一次就會溢位閃退。
enum MuseumLimit {
    static let amount = 1_000_000_000

    static func clamp(_ number: Int) -> Int { min(amount, max(0, number)) }
}

private extension KeyedDecodingContainer {
    /// 沒有這一欄、或讀不懂，都是 nil。
    func value<Value: Decodable>(_ key: Key) -> Value? {
        try? decodeIfPresent(Value.self, forKey: key)
    }

    /// 數量：負的夾到 0。
    func amount(_ key: Key, _ fallback: Int = 0) -> Int {
        let number: Int? = value(key)
        return MuseumLimit.clamp(number ?? fallback)
    }

    /// 文字清單：壞掉的那幾個跳過。整欄讀不懂是 nil。
    func list(_ key: Key) -> [String]? {
        let items: [LooseItem<String>?]? = value(key)
        return items?.compactMap { $0?.value }
    }
}
