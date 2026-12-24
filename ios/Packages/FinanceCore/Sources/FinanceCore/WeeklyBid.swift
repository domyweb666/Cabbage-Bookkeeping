import Foundation

// 每週喊價（多米 2026-12-23）：週一、週二喊一個金額，這週那一組花不超過就守住，下週一以後揭曉，來一條魚。
// 規則照 docs/每週喊價規劃-2026-12-23.md，試玩版在 design/aquarium/play-bid/rules.js。
// - 一週從週一算到週日，用 Reconcile.weekStart。
// - 揭曉那一刻算定，之後補記、改金額都不再重算。
// - 傳進來的紀錄要先過濾成自己記的（共用帳本對方記的不算），這裡只看是哪一本帳。
// 都是純函式，改的只有傳進來的那份 state。畫面要說的話不放這裡。

/// 每週喊價的數值。要調難度只改這裡。
public struct WeeklyBidParams: Hashable, Sendable {
    /// 三級金額各是平常的百分之幾。
    public var smallPercent = 95
    public var mediumPercent = 82
    public var largePercent = 70
    /// 金額取到幾元。
    public var roundTo = 10
    /// 一週至少幾天有記帳才算記完整。
    public var fullWeekDays = 4
    /// 至少幾個記完整的週才能喊。
    public var minFullWeeks = 3
    /// 最近幾個記完整的週裡，至少幾週那一組有花到才拿出來喊。
    public var recentWeeks = 4
    public var minSpentWeeks = 3
    /// 平常：拿最近幾週算、最少要幾週、往回最多看幾週。
    public var usualWeeks = 4
    public var minUsualWeeks = 3
    public var lookbackWeeks = 12
    /// 哪幾天能喊、哪幾天能改喊（0 是週一、6 是週日）。
    public var bidDays: ClosedRange<Int> = 0...1
    public var changeDays: ClosedRange<Int> = 3...4
    /// 喊了的那一週至少幾天有記帳（或按過今天沒花錢），才分得出守住沒守住。
    public var minRecordedDays = 4
    /// 同一個月守住幾週，多給 bonusFish，一個月一次。
    public var keepsForBonus = 3
    public var bonusFish = "B13"

    public init() {}

    public static let standard = WeeklyBidParams()
}

/// 喊得了的四組。rawValue 會進存檔，不能改。
public enum WeeklyBidGroup: String, Codable, CaseIterable, Sendable {
    case food, transport, fun, shopping

    /// 對到分類目錄的哪一組（TxCategory.group）。
    public var categoryGroup: String {
        switch self {
        case .food: return "吃喝"
        case .transport: return "交通"
        case .fun: return "玩樂"
        case .shopping: return "購物"
        }
    }

    /// 這個分類屬於哪一組。自己新增的看使用者選的 bidGroup，沒選是 nil；收入、其他組也是 nil。
    public static func of(_ category: TxCategory) -> WeeklyBidGroup? {
        guard category.kind == .expense else { return nil }
        if let picked = category.bidGroup { return picked }
        for group in WeeklyBidGroup.allCases where group.categoryGroup == category.group {
            return group
        }
        return nil
    }

    /// 守住哪一級來哪一條魚。
    public func fish(_ level: WeeklyBidLevel) -> String {
        let ids: [String]
        switch self {
        case .food: ids = ["B01", "B02", "B03"]
        case .transport: ids = ["B04", "B05", "B06"]
        case .fun: ids = ["B07", "B08", "B09"]
        case .shopping: ids = ["B10", "B11", "B12"]
        }
        switch level {
        case .small: return ids[0]
        case .medium: return ids[1]
        case .large: return ids[2]
        }
    }
}

/// 三級：金額越低，魚越大。rawValue 會進存檔，不能改。
public enum WeeklyBidLevel: String, Codable, CaseIterable, Sendable {
    case small, medium, large
}

/// 三級各是多少錢。
public struct WeeklyBidLimits: Codable, Hashable, Sendable {
    public let small: Int
    public let medium: Int
    public let large: Int

    public init(small: Int, medium: Int, large: Int) {
        self.small = small
        self.medium = medium
        self.large = large
    }

    public func amount(_ level: WeeklyBidLevel) -> Int {
        switch level {
        case .small: return small
        case .medium: return medium
        case .large: return large
        }
    }
}

/// 喊了的一次。之後要加欄位一律用 Optional，舊存檔才讀得出來。
public struct WeeklyBid: Codable, Hashable, Sendable {
    /// 那一週的週一（yyyy-MM-dd）。
    public let weekStart: String
    public let group: WeeklyBidGroup
    /// 喊的時候在哪一本帳，就算那一本。
    public let ledgerId: UUID
    /// 喊的時候平常一週花多少。
    public let usual: Int
    public let limits: WeeklyBidLimits
    public internal(set) var level: WeeklyBidLevel
    /// 哪一天喊的。
    public let placedOn: String
    /// 改喊之前是哪一級、哪一天改的。沒改過是 nil。
    public internal(set) var changedFrom: WeeklyBidLevel?
    public internal(set) var changedOn: String?
    /// 問過要不要改喊，選了照原本的，哪一天選的。沒選過是 nil。
    public internal(set) var keptOn: String?

    public init(
        weekStart: String, group: WeeklyBidGroup, ledgerId: UUID, usual: Int, limits: WeeklyBidLimits,
        level: WeeklyBidLevel, placedOn: String
    ) {
        self.weekStart = weekStart
        self.group = group
        self.ledgerId = ledgerId
        self.usual = usual
        self.limits = limits
        self.level = level
        self.placedOn = placedOn
        self.changedFrom = nil
        self.changedOn = nil
        self.keptOn = nil
    }

    /// 現在喊的金額。
    public var limit: Int { limits.amount(level) }

    public var isChanged: Bool { changedOn != nil }

    /// 改喊問過了：改了，或說照原本的。這週就不再問。
    public var isSettled: Bool { isChanged || keptOn != nil }
}

/// 揭曉的結果。rawValue 會進存檔，不能改。
public enum WeeklyBidOutcome: String, Codable, Sendable {
    /// 守住了。
    case kept
    /// 沒守住。
    case missed
    /// 紀錄太少，不算守住也不算沒守住。
    case tooFewRecords
}

/// 揭曉過的一週。寫進 history 就定案。
public struct WeeklyBidResult: Codable, Hashable, Sendable {
    public let bid: WeeklyBid
    public let outcome: WeeklyBidOutcome
    /// 揭曉那一刻，那一週花了多少、幾天有記。
    public let spent: Int
    public let recordedDays: Int
    /// 守住來的魚。沒守住、紀錄太少是 nil。
    public let fish: String?
    /// 這個月守住滿 3 週多來的那一條。
    public let bonusFish: String?
    /// 第一次沒守住：寄居蟹搬進來。
    public let bringsHermitCrab: Bool
    public let revealedOn: String

    public init(
        bid: WeeklyBid, outcome: WeeklyBidOutcome, spent: Int, recordedDays: Int, fish: String?,
        bonusFish: String?, bringsHermitCrab: Bool, revealedOn: String
    ) {
        self.bid = bid
        self.outcome = outcome
        self.spent = spent
        self.recordedDays = recordedDays
        self.fish = fish
        self.bonusFish = bonusFish
        self.bringsHermitCrab = bringsHermitCrab
        self.revealedOn = revealedOn
    }

    private enum CodingKeys: String, CodingKey {
        case bid, outcome, spent, recordedDays, fish, bonusFish, bringsHermitCrab, revealedOn
    }

    /// 喊了什麼、結果如何一定要有，其他沒有就用初值。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        bid = try box.decode(WeeklyBid.self, forKey: .bid)
        outcome = try box.decode(WeeklyBidOutcome.self, forKey: .outcome)
        spent = try box.decodeIfPresent(Int.self, forKey: .spent) ?? 0
        recordedDays = try box.decodeIfPresent(Int.self, forKey: .recordedDays) ?? 0
        fish = try box.decodeIfPresent(String.self, forKey: .fish)
        bonusFish = try box.decodeIfPresent(String.self, forKey: .bonusFish)
        bringsHermitCrab = try box.decodeIfPresent(Bool.self, forKey: .bringsHermitCrab) ?? false
        revealedOn = try box.decodeIfPresent(String.self, forKey: .revealedOn) ?? ""
    }
}

/// 每週喊價的進度，放在 AquariumState.bids。
public struct WeeklyBidState: Codable, Hashable, Sendable {
    /// 喊了、還沒揭曉的那一週。
    public var current: WeeklyBid?
    /// 揭曉過的，舊的在前。
    public var history: [WeeklyBidResult]
    /// 魚代號 → 守住來過幾次（含 B13）。寄居蟹不記在這裡。
    public var fishCounts: [String: Int]
    /// 按過「今天沒花錢」的日子（yyyy-MM-dd）。
    public var noSpendDays: [String]

    public init() {
        current = nil
        history = []
        fishCounts = [:]
        noSpendDays = []
    }

    private enum CodingKeys: String, CodingKey {
        case current, history, fishCounts, noSpendDays
    }

    /// 讀不懂的那一筆是 nil，不連累其他筆。
    private struct SavedResult: Decodable {
        let value: WeeklyBidResult?

        init(from decoder: Decoder) throws {
            value = try? WeeklyBidResult(from: decoder)
        }
    }

    /// 每一欄都是「有就讀、沒有用初值」。比這一版新、讀不懂的喊價和結果只丟掉那一筆，其他照留。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        current = try? box.decodeIfPresent(WeeklyBid.self, forKey: .current)
        let saved: [SavedResult] = (try? box.decodeIfPresent([SavedResult].self, forKey: .history)) ?? []
        history = saved.compactMap { $0.value }
        fishCounts = try box.decodeIfPresent([String: Int].self, forKey: .fishCounts) ?? [:]
        noSpendDays = try box.decodeIfPresent([String].self, forKey: .noSpendDays) ?? []
    }

    /// 這本帳那一週喊過這一組沒有（還沒揭曉的也算）。
    func hasBid(_ group: WeeklyBidGroup, week: String, ledger: UUID) -> Bool {
        if let bid = current, bid.weekStart == week, bid.group == group, bid.ledgerId == ledger { return true }
        return history.contains { item in
            item.bid.weekStart == week && item.bid.group == group && item.bid.ledgerId == ledger
        }
    }

    /// 這一組上次喊價時存下來的平常。沒喊過是 nil。
    func lastUsual(_ group: WeeklyBidGroup, ledger: UUID) -> Int? {
        history.last { $0.bid.group == group && $0.bid.ledgerId == ledger }?.bid.usual
    }
}

/// 算喊價要看的東西。transactions 先過濾成自己記的。
public struct WeeklyBidInput: Sendable {
    public let transactions: [Txn]
    /// 現在開著的那本帳。已經喊了的那一週，算的是喊的時候那一本。
    public let ledger: UUID
    public let book: CategoryBook
    public let days: Days
    public let today: String

    public init(transactions: [Txn], ledger: UUID, book: CategoryBook, days: Days, today: String) {
        self.transactions = transactions
        self.ledger = ledger
        self.book = book
        self.days = days
        self.today = today
    }

    /// 今天那一週的週一。
    var week: String { Reconcile.weekStart(of: today, days: days) }

    /// 今天是這週第幾天：0 是週一、6 是週日。
    var dayIndex: Int { (days.weekday(of: today) + 6) % 7 }
}

/// 可以喊的一組。
public struct WeeklyBidOffer: Hashable, Sendable {
    public let group: WeeklyBidGroup
    /// 平常一週花多少。
    public let usual: Int
    public let limits: WeeklyBidLimits
    /// 上週這一組花了多少。
    public let lastWeekSpent: Int
    /// 上週喊過這一組。
    public let wasLastWeek: Bool
}

/// 這一組為什麼不能喊。
public enum WeeklyBidProblem: Hashable, Sendable {
    /// 記完整的週不夠，還差幾週。
    case notEnoughWeeks(short: Int)
    /// 週數夠了，這一組偶爾才花一次。
    case notRegular
}

/// 進行到哪。
public struct WeeklyBidProgress: Hashable, Sendable {
    public let bid: WeeklyBid
    /// 這週那一組花了多少。
    public let spent: Int
    /// 含今天還剩幾天（週一 7、週日 1）。
    public let daysLeft: Int

    /// 還能花多少。超過了是 0。
    public var left: Int { max(0, bid.limit - spent) }

    /// 超過多少。沒超過是 0。
    public var over: Int { max(0, spent - bid.limit) }
}

/// 畫面現在要顯示哪一種。
public enum WeeklyBidStage: Hashable, Sendable {
    /// 什麼都沒有：過了週二沒喊，或這週的已經結束。
    case nothing
    /// 沒有一組能喊。weeksShort 是還差幾個記完整的週；0 是週數夠了，但沒有常花的組。
    case unavailable(weeksShort: Int)
    /// 可以喊，第一個是推薦的。
    case canBid([WeeklyBidOffer])
    case running(WeeklyBidProgress)
    /// 進行中，而且今天可以改喊成這幾級。
    case canChange(WeeklyBidProgress, levels: [WeeklyBidLevel])
    /// 那一週過完了，等揭曉。
    case waitingReveal(WeeklyBid)
}

/// 一本帳每一週的樣子：哪幾天有記、四組各花多少、有沒有補大概的數字。
struct WeeklyBidWeeks {
    private var recorded: [String: Set<String>] = [:]
    private var spending: [String: [WeeklyBidGroup: Int]] = [:]
    private var estimated = Set<String>()

    init(_ input: WeeklyBidInput) {
        let days = input.days
        let rows = input.transactions.filter { $0.deletedAt == nil && $0.belongs(to: input.ledger) }

        // 日子排好再往後走，同一週只算一次週一。
        var weekOf: [String: String] = [:]
        var start = ""
        var end = ""
        for day in Set(rows.map { $0.occurredOn }).sorted() {
            if start.isEmpty || day > end {
                start = Reconcile.weekStart(of: day, days: days)
                end = days.adding(days: 6, to: start)
            }
            weekOf[day] = start
        }

        var groupOf: [UUID: WeeklyBidGroup] = [:]
        var looked = Set<UUID>()
        for row in rows {
            if let range = row.estimate { markEstimate(range, days: days) }
            guard let week = weekOf[row.occurredOn] else { continue }
            if row.fixed == nil { recorded[week, default: []].insert(row.occurredOn) }
            guard WeeklyBidRules.isCounted(row) else { continue }
            if looked.insert(row.categoryId).inserted {
                groupOf[row.categoryId] = WeeklyBidGroup.of(input.book.category(of: row))
            }
            guard let group = groupOf[row.categoryId] else { continue }
            spending[week, default: [:]][group, default: 0] += row.amount
        }
    }

    /// 補的那幾天碰到的每一週都算有大概的數字。
    private mutating func markEstimate(_ range: DayRange, days: Days) {
        guard days.date(of: range.from) != nil, days.date(of: range.to) != nil else { return }
        var week = Reconcile.weekStart(of: range.from, days: days)
        while week <= range.to {
            estimated.insert(week)
            let next = days.adding(days: 7, to: week)
            guard next > week else { return }
            week = next
        }
    }

    func spent(_ group: WeeklyBidGroup, week: String) -> Int {
        spending[week]?[group] ?? 0
    }

    /// 某一週以前記完整的週，新的在前。
    func full(before week: String, params: WeeklyBidParams) -> [String] {
        let kept: [String] = recorded.keys.filter { (start: String) -> Bool in
            guard start < week, !estimated.contains(start) else { return false }
            return (recorded[start]?.count ?? 0) >= params.fullWeekDays
        }
        return kept.sorted(by: >)
    }
}

public enum WeeklyBidRules {
    // MARK: - 哪些紀錄要算

    /// 金額要算進喊價的紀錄：沒刪、支出、不是固定支出自動記的、不是一次性。哪一本帳、哪一週另外看。
    static func isCounted(_ row: Txn) -> Bool {
        row.deletedAt == nil && row.type == .expense && row.fixed == nil && !row.isOneOff
    }

    /// 喊了的那一週、那一組、那一本帳，現在花了多少。
    public static func spent(for bid: WeeklyBid, _ input: WeeklyBidInput) -> Int {
        let end = input.days.adding(days: 6, to: bid.weekStart)
        var total = 0
        for row in input.transactions {
            guard isCounted(row), row.belongs(to: bid.ledgerId) else { continue }
            guard row.occurredOn >= bid.weekStart, row.occurredOn <= end else { continue }
            guard WeeklyBidGroup.of(input.book.category(of: row)) == bid.group else { continue }
            total += row.amount
        }
        return total
    }

    /// 喊了的那一週有幾天記了帳，加上按過今天沒花錢的日子。同一天只算一次。
    public static func recordedDays(for bid: WeeklyBid, state: WeeklyBidState, _ input: WeeklyBidInput) -> Int {
        let end = input.days.adding(days: 6, to: bid.weekStart)
        var found = Set<String>()
        for row in input.transactions {
            guard row.deletedAt == nil, row.fixed == nil, row.belongs(to: bid.ledgerId) else { continue }
            guard row.occurredOn >= bid.weekStart, row.occurredOn <= end else { continue }
            found.insert(row.occurredOn)
        }
        for day in state.noSpendDays where day >= bid.weekStart && day <= end {
            found.insert(day)
        }
        return found.count
    }

    /// 按了「今天沒花錢」。同一天按幾次都只記一次。
    public static func markNoSpend(_ state: inout WeeklyBidState, on day: String) {
        guard !state.noSpendDays.contains(day) else { return }
        state.noSpendDays.append(day)
    }

    // MARK: - 能喊哪一組、平常多少

    /// 現在能喊的組，推薦的排第一：上週喊過的排最後，其他照平常花多少從高到低。不管今天星期幾。
    public static func offers(
        state: WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard
    ) -> [WeeklyBidOffer] {
        offers(state: state, weeks: WeeklyBidWeeks(input), input, params: params)
    }

    /// 這一組為什麼不能喊。能喊是 nil。
    public static func problem(
        _ group: WeeklyBidGroup, state: WeeklyBidState, _ input: WeeklyBidInput,
        params: WeeklyBidParams = .standard
    ) -> WeeklyBidProblem? {
        problem(group, state: state, weeks: WeeklyBidWeeks(input), input, params: params)
    }

    /// 這一組平常一週花多少。資料不夠、也沒喊過是 nil。
    public static func usual(
        _ group: WeeklyBidGroup, state: WeeklyBidState, _ input: WeeklyBidInput,
        params: WeeklyBidParams = .standard
    ) -> Int? {
        usual(group, state: state, weeks: WeeklyBidWeeks(input), input, params: params)
    }

    /// 平常的 95%、82%、70%，各取到十元。
    public static func limits(usual: Int, params: WeeklyBidParams = .standard) -> WeeklyBidLimits {
        WeeklyBidLimits(
            small: rounded(usual * params.smallPercent, over: 100, params: params),
            medium: rounded(usual * params.mediumPercent, over: 100, params: params),
            large: rounded(usual * params.largePercent, over: 100, params: params)
        )
    }

    private static func offers(
        state: WeeklyBidState, weeks: WeeklyBidWeeks, _ input: WeeklyBidInput, params: WeeklyBidParams
    ) -> [WeeklyBidOffer] {
        let lastWeek = input.days.adding(days: -7, to: input.week)
        var list: [WeeklyBidOffer] = []
        for group in WeeklyBidGroup.allCases {
            guard problem(group, state: state, weeks: weeks, input, params: params) == nil else { continue }
            guard let normal = usual(group, state: state, weeks: weeks, input, params: params) else { continue }
            list.append(WeeklyBidOffer(
                group: group, usual: normal, limits: limits(usual: normal, params: params),
                lastWeekSpent: weeks.spent(group, week: lastWeek),
                wasLastWeek: state.hasBid(group, week: lastWeek, ledger: input.ledger)
            ))
        }
        // 平常一樣多就照四組的順序。
        let order = WeeklyBidGroup.allCases
        return list.sorted { (a: WeeklyBidOffer, b: WeeklyBidOffer) -> Bool in
            if a.wasLastWeek != b.wasLastWeek { return !a.wasLastWeek }
            if a.usual != b.usual { return a.usual > b.usual }
            return (order.firstIndex(of: a.group) ?? 0) < (order.firstIndex(of: b.group) ?? 0)
        }
    }

    private static func problem(
        _ group: WeeklyBidGroup, state: WeeklyBidState, weeks: WeeklyBidWeeks, _ input: WeeklyBidInput,
        params: WeeklyBidParams
    ) -> WeeklyBidProblem? {
        let full = weeks.full(before: input.week, params: params)
        if full.count < params.minFullWeeks { return .notEnoughWeeks(short: params.minFullWeeks - full.count) }
        let spentWeeks = full.prefix(params.recentWeeks).filter { weeks.spent(group, week: $0) > 0 }.count
        if spentWeeks < params.minSpentWeeks { return .notRegular }
        guard let normal = usual(group, state: state, weeks: weeks, input, params: params) else {
            // 週數夠，可是都太舊了，又沒有上次的數字可以用。
            let recent = usualWeeks(group, state: state, weeks: weeks, input, params: params).count
            return .notEnoughWeeks(short: max(1, params.minUsualWeeks - recent))
        }
        return normal > 0 ? nil : .notRegular
    }

    /// 拿來算平常的週：記完整、沒喊這一組、往回最多 lookbackWeeks 週，新的在前。
    private static func usualWeeks(
        _ group: WeeklyBidGroup, state: WeeklyBidState, weeks: WeeklyBidWeeks, _ input: WeeklyBidInput,
        params: WeeklyBidParams
    ) -> [String] {
        let oldest = input.days.adding(days: -7 * params.lookbackWeeks, to: input.week)
        let free = weeks.full(before: input.week, params: params).filter { week in
            week >= oldest && !state.hasBid(group, week: week, ledger: input.ledger)
        }
        return Array(free.prefix(params.usualWeeks))
    }

    private static func usual(
        _ group: WeeklyBidGroup, state: WeeklyBidState, weeks: WeeklyBidWeeks, _ input: WeeklyBidInput,
        params: WeeklyBidParams
    ) -> Int? {
        let picked = usualWeeks(group, state: state, weeks: weeks, input, params: params)
        guard !picked.isEmpty, picked.count >= params.minUsualWeeks else {
            return state.lastUsual(group, ledger: input.ledger)
        }
        let amounts: [Int] = picked.map { weeks.spent(group, week: $0) }.sorted()
        let middle = amounts.count / 2
        if amounts.count % 2 == 1 { return rounded(amounts[middle], over: 1, params: params) }
        return rounded(amounts[middle - 1] + amounts[middle], over: 2, params: params)
    }

    /// value ÷ divisor，四捨五入到 roundTo 元。只用整數算，不會有小數誤差。
    private static func rounded(_ value: Int, over divisor: Int, params: WeeklyBidParams) -> Int {
        let unit = divisor * params.roundTo
        return (value + unit / 2) / unit * params.roundTo
    }

    // MARK: - 喊、改喊

    /// 喊價。只有週一、週二，一週一次，上一次的要先揭曉。不能喊就什麼都不動，回傳 false。
    @discardableResult
    public static func place(
        _ group: WeeklyBidGroup, level: WeeklyBidLevel, state: inout WeeklyBidState, _ input: WeeklyBidInput,
        params: WeeklyBidParams = .standard
    ) -> Bool {
        guard isOpenForBid(state, input, params: params) else { return false }
        let list = offers(state: state, input, params: params)
        guard let offer = list.first(where: { $0.group == group }) else { return false }
        state.current = WeeklyBid(
            weekStart: input.week, group: group, ledgerId: input.ledger, usual: offer.usual, limits: offer.limits,
            level: level, placedOn: input.today
        )
        return true
    }

    /// 今天能不能喊，先不管有沒有組可以喊。
    private static func isOpenForBid(
        _ state: WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams
    ) -> Bool {
        guard state.current == nil, params.bidDays.contains(input.dayIndex) else { return false }
        let week = input.week
        return !state.history.contains { $0.bid.weekStart == week }
    }

    /// 現在可以改喊成哪幾級：週四、週五，這週還沒決定過，而且目前花費沒超過那一級。不能改是空的。
    public static func changeLevels(
        state: WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard
    ) -> [WeeklyBidLevel] {
        guard let bid = state.current, !bid.isSettled, bid.weekStart == input.week,
              params.changeDays.contains(input.dayIndex) else { return [] }
        let used = spent(for: bid, input)
        return WeeklyBidLevel.allCases.filter { $0 != bid.level && used <= bid.limits.amount($0) }
    }

    /// 改喊，一週一次。不能改就什麼都不動，回傳 false。
    @discardableResult
    public static func change(
        to level: WeeklyBidLevel, state: inout WeeklyBidState, _ input: WeeklyBidInput,
        params: WeeklyBidParams = .standard
    ) -> Bool {
        guard var bid = state.current,
              changeLevels(state: state, input, params: params).contains(level) else { return false }
        bid.changedFrom = bid.level
        bid.changedOn = input.today
        bid.level = level
        state.current = bid
        return true
    }

    // MARK: - 揭曉

    /// 喊了的那一週過完了沒（下週一起）。
    public static func canReveal(state: WeeklyBidState, today: String, days: Days) -> Bool {
        guard let bid = state.current else { return false }
        return today >= days.adding(days: 7, to: bid.weekStart)
    }

    /// 揭曉：算定結果、寫進 history、記下來的魚。還不能揭曉回 nil，什麼都不動。
    public static func reveal(
        _ state: inout WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard
    ) -> WeeklyBidResult? {
        guard let bid = state.current, canReveal(state: state, today: input.today, days: input.days) else {
            return nil
        }
        let used = spent(for: bid, input)
        let recorded = recordedDays(for: bid, state: state, input)
        let outcome: WeeklyBidOutcome
        if recorded < params.minRecordedDays {
            outcome = .tooFewRecords
        } else {
            outcome = used <= bid.limit ? .kept : .missed
        }
        let fish: String? = outcome == .kept ? bid.group.fish(bid.level) : nil
        let bonus: String? = outcome == .kept && earnsBonus(state, week: bid.weekStart, params: params)
            ? params.bonusFish : nil
        let missedBefore = state.history.contains { $0.outcome == .missed }
        let result = WeeklyBidResult(
            bid: bid, outcome: outcome, spent: used, recordedDays: recorded, fish: fish, bonusFish: bonus,
            bringsHermitCrab: outcome == .missed && !missedBefore, revealedOn: input.today
        )
        for id in [fish, bonus].compactMap({ $0 }) {
            state.fishCounts[id, default: 0] += 1
        }
        state.history.append(result)
        state.current = nil
        return result
    }

    /// 加上這一週，這個月守住滿 keepsForBonus 週了，而且這個月還沒給過。一週算在它的週一那個月。
    private static func earnsBonus(_ state: WeeklyBidState, week: String, params: WeeklyBidParams) -> Bool {
        let month = String(week.prefix(7))
        let sameMonth = state.history.filter { $0.bid.weekStart.hasPrefix(month) }
        if sameMonth.contains(where: { $0.bonusFish != nil }) { return false }
        return sameMonth.filter { $0.outcome == .kept }.count + 1 >= params.keepsForBonus
    }

    // MARK: - 給畫面用的

    /// 喊了、還沒揭曉的那一週進行到哪。沒喊是 nil。
    public static func progress(state: WeeklyBidState, _ input: WeeklyBidInput) -> WeeklyBidProgress? {
        guard let bid = state.current else { return nil }
        let daysLeft: Int
        if input.week == bid.weekStart {
            daysLeft = 7 - input.dayIndex
        } else {
            // 換時區讓日期倒退回上一週，當作整週都還在。
            daysLeft = input.today < bid.weekStart ? 7 : 0
        }
        return WeeklyBidProgress(bid: bid, spent: spent(for: bid, input), daysLeft: daysLeft)
    }

    /// 現在是哪個階段。
    public static func stage(
        state: WeeklyBidState, _ input: WeeklyBidInput, params: WeeklyBidParams = .standard
    ) -> WeeklyBidStage {
        if let bid = state.current, canReveal(state: state, today: input.today, days: input.days) {
            return .waitingReveal(bid)
        }
        if let now = progress(state: state, input) {
            let levels = changeLevels(state: state, input, params: params)
            return levels.isEmpty ? .running(now) : .canChange(now, levels: levels)
        }
        let weeks = WeeklyBidWeeks(input)
        let list = offers(state: state, weeks: weeks, input, params: params)
        if list.isEmpty {
            return .unavailable(weeksShort: weeksShort(state: state, weeks: weeks, input, params: params))
        }
        return isOpenForBid(state, input, params: params) ? .canBid(list) : .nothing
    }

    /// 最快還要幾個記完整的週才有一組能喊。0 是週數夠了，但沒有常花的組。
    private static func weeksShort(
        state: WeeklyBidState, weeks: WeeklyBidWeeks, _ input: WeeklyBidInput, params: WeeklyBidParams
    ) -> Int {
        var shortest: Int?
        for group in WeeklyBidGroup.allCases {
            let found = problem(group, state: state, weeks: weeks, input, params: params)
            guard case .notEnoughWeeks(let short)? = found else { continue }
            shortest = min(shortest ?? short, short)
        }
        return shortest ?? 0
    }
}
