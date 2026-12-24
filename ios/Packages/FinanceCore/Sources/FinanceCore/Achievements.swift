import Foundation

// 成就（多米 2026-12-15，照豆鍵的做法）。
// 獎勵「有在記」和「把 app 弄成自己的」，不獎勵花得多、也不獎勵花得少。
// 不做連續天數：斷了像被罰。改數「有記帳的日子加起來幾天」，只會增加。
// 全部帳本一起算；刪掉的紀錄不算；固定支出自動記的不算「有在記」。
// 這個檔只有定義和算法，不碰存檔和畫面。名稱和條件的字在 App 的 Words+Achievements.swift，用代號取。

/// 一個成就的定義。
public struct Achievement: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Sendable {
        /// 一筆一筆記
        case records
        /// 記了多久
        case days
        /// 把 app 弄成自己的
        case setup
        /// 預算和存錢
        case plan
    }

    /// 這個成就看哪一個數字（AchievementSnapshot 裡的哪一欄）。
    public enum Metric: String, Sendable {
        case records, notes, backfilled, busiestDay, oneDollar
        case recordDays, daysSinceFirst
        case customCategories, fixedItems, secondLedger, invoices, exports, versionCopied
        case budgets, monthsWithinBudget, savingsStarted, savingsReached
    }

    /// 代號：R 記帳、D 日子、S 打理、P 規劃。字串、存檔、之後的貼紙圖都用它，定了就不改。
    public let id: String
    public let category: Category
    public let metric: Metric
    /// 數到這麼多就拿到。1 代表做過一次就算，沒有進度環。
    public let goal: Int
    /// 秘密：沒拿到時不說名稱和條件。
    public let secret: Bool
    /// 還沒有貼紙圖時，圖章中間畫的系統符號（都是 iOS 17 就有的）。
    public let symbol: String

    init(_ id: String, _ category: Category, _ metric: Metric, goal: Int = 1, secret: Bool = false, symbol: String) {
        self.id = id
        self.category = category
        self.metric = metric
        self.goal = goal
        self.secret = secret
        self.symbol = symbol
    }

    /// 累積型：沒拿到時剪影外面一圈進度環。
    public var isCumulative: Bool { goal > 1 }

    /// 貼紙圖在 Assets 裡的名字。沒有這張圖時畫面自己畫圖章。
    public var imageName: String { "Achievement-" + id }

    /// 沒拿到用灰色那張；秘密的沒拿到時一律用問號那張，不先露出圖。
    public func stickerName(earned: Bool) -> String {
        if earned { return imageName }
        return (secret ? "Achievement-secret" : imageName) + "-locked"
    }
}

extension Achievement {
    // 門檻全部是暫定的，要調只改這一張表。調低了，下次打開就會補給；調高了，已經拿到的不收回。
    public static let all: [Achievement] = [
        // 記帳
        Achievement("R01", .records, .records, symbol: "leaf.fill"),
        Achievement("R02", .records, .records, goal: 10, symbol: "carrot.fill"),
        Achievement("R03", .records, .records, goal: 100, symbol: "basket.fill"),
        Achievement("R04", .records, .records, goal: 500, symbol: "cart.fill"),
        Achievement("R05", .records, .records, goal: 1000, symbol: "box.truck.fill"),
        Achievement("R06", .records, .notes, goal: 20, symbol: "square.and.pencil"),
        Achievement("R07", .records, .backfilled, symbol: "clock.arrow.circlepath"),
        Achievement("R08", .records, .busiestDay, goal: 10, secret: true, symbol: "bag.fill"),
        Achievement("R09", .records, .oneDollar, secret: true, symbol: "1.circle.fill"),
        // 日子
        Achievement("D01", .days, .recordDays, goal: 7, symbol: "sun.max.fill"),
        Achievement("D02", .days, .recordDays, goal: 30, symbol: "hand.wave.fill"),
        Achievement("D03", .days, .recordDays, goal: 100, symbol: "heart.fill"),
        Achievement("D04", .days, .recordDays, goal: 365, symbol: "house.fill"),
        Achievement("D05", .days, .daysSinceFirst, goal: 30, symbol: "moon.fill"),
        Achievement("D06", .days, .daysSinceFirst, goal: 365, symbol: "gift.fill"),
        // 打理
        Achievement("S01", .setup, .customCategories, symbol: "tag.fill"),
        Achievement("S02", .setup, .fixedItems, symbol: "calendar.badge.clock"),
        Achievement("S03", .setup, .secondLedger, symbol: "books.vertical.fill"),
        Achievement("S04", .setup, .invoices, symbol: "qrcode.viewfinder"),
        Achievement("S05", .setup, .exports, symbol: "square.and.arrow.up.fill"),
        Achievement("S06", .setup, .versionCopied, secret: true, symbol: "magnifyingglass"),
        // 規劃
        Achievement("P01", .plan, .budgets, symbol: "flag.fill"),
        Achievement("P02", .plan, .monthsWithinBudget, symbol: "checkmark.seal.fill"),
        Achievement("P03", .plan, .savingsStarted, symbol: "banknote.fill"),
        Achievement("P04", .plan, .savingsReached, symbol: "star.fill"),
    ]

    /// 用代號找。不認得的代號（例如比這一版新的紀錄）回傳 nil。
    public static func named(_ id: String) -> Achievement? {
        all.first { $0.id == id }
    }

    public static func of(_ category: Category) -> [Achievement] {
        all.filter { $0.category == category }
    }
}

/// 紀錄以外、App 那邊才知道的事。
public struct AchievementExtras: Equatable, Sendable {
    /// 設過幾項固定支出（還在用的）。
    public var fixedItems: Int
    /// 還在用的帳本有幾本。
    public var ledgers: Int
    /// 掃發票記下的張數。
    public var invoices: Int
    /// 匯出過幾次。
    public var exports: Int
    /// 長按過設定頁最下面的版本號。
    public var versionCopied: Bool
    /// 有一個進行中的存錢。
    public var savingsStarted: Bool
    /// 存錢存到訂的金額了。
    public var savingsReached: Bool

    public init(
        fixedItems: Int = 0, ledgers: Int = 1, invoices: Int = 0, exports: Int = 0, versionCopied: Bool = false,
        savingsStarted: Bool = false, savingsReached: Bool = false
    ) {
        self.fixedItems = fixedItems
        self.ledgers = ledgers
        self.invoices = invoices
        self.exports = exports
        self.versionCopied = versionCopied
        self.savingsStarted = savingsStarted
        self.savingsReached = savingsReached
    }
}

/// 某一刻數到的數字。判斷拿到了沒只看這一份。
public struct AchievementSnapshot: Equatable, Sendable {
    /// 自己記的、還在的紀錄筆數（支出、收入都算）。
    public var records = 0
    /// 有寫備註的筆數。
    public var notes = 0
    /// 補記以前日子的筆數：記下那天比紀錄的日期晚。
    public var backfilled = 0
    /// 筆數最多的那一天有幾筆（看紀錄的日期）。
    public var busiestDay = 0
    /// 金額剛好 1 元的筆數。
    public var oneDollar = 0
    /// 有記帳的日子加起來幾天。看的是「哪一天打開來記的」，一次補記十天的份只算一天。
    public var recordDays = 0
    /// 第一次記帳到今天隔了幾天。
    public var daysSinceFirst = 0
    /// 自己加的分類有幾個（刪掉的不算）。
    public var customCategories = 0
    public var fixedItems = 0
    public var ledgers = 1
    public var invoices = 0
    public var exports = 0
    public var versionCopied = false
    /// 訂過的預算有幾筆（整個月的、某一類的都算；改成 0 的不算）。
    public var budgets = 0
    /// 過完的月份裡，支出沒超過預算的有幾個月。
    public var monthsWithinBudget = 0
    public var savingsStarted = false
    public var savingsReached = false

    public init() {}

    public func value(_ metric: Achievement.Metric) -> Int {
        switch metric {
        case .records: return records
        case .notes: return notes
        case .backfilled: return backfilled
        case .busiestDay: return busiestDay
        case .oneDollar: return oneDollar
        case .recordDays: return recordDays
        case .daysSinceFirst: return daysSinceFirst
        case .customCategories: return customCategories
        case .fixedItems: return fixedItems
        // 第一本本來就有，開了第二本才算；做過一次就算的，不畫進度環。
        case .secondLedger: return ledgers >= 2 ? 1 : 0
        case .invoices: return invoices
        case .exports: return exports
        case .versionCopied: return versionCopied ? 1 : 0
        case .budgets: return budgets
        case .monthsWithinBudget: return monthsWithinBudget
        case .savingsStarted: return savingsStarted ? 1 : 0
        case .savingsReached: return savingsReached ? 1 : 0
        }
    }
}

extension AchievementSnapshot {
    /// 從全部帳本的資料算一次。transactions、budgets 給全部帳本的，刪掉的也可以在裡面。
    public init(
        transactions: [Txn], budgets: [Budget], book: CategoryBook, today: String, days: Days,
        extras: AchievementExtras = AchievementExtras()
    ) {
        self.init()
        let alive = transactions.filter { $0.deletedAt == nil }
        // 固定支出到期自己記的不是人記的，不算「有在記」。
        let hand = alive.filter { $0.fixed == nil }
        countRecords(hand, today: today, days: days)

        customCategories = Self.customCategories(in: book)
        // 固定支出：App 給的是目前這本還在用的；別本的看有沒有自動記過的紀錄（刪掉的那筆也算設過）。
        let posted = Set(transactions.compactMap { $0.fixed?.itemId })
        fixedItems = max(extras.fixedItems, posted.count)
        ledgers = extras.ledgers
        invoices = extras.invoices
        exports = extras.exports
        versionCopied = extras.versionCopied
        self.budgets = budgets.filter { $0.amount > 0 }.count
        monthsWithinBudget = Self.monthsWithinBudget(alive: alive, budgets: budgets, today: today)
        savingsStarted = extras.savingsStarted || extras.savingsReached
        savingsReached = extras.savingsReached
    }

    /// 跟紀錄有關的幾個數字，一次掃完。
    private mutating func countRecords(_ hand: [Txn], today: String, days: Days) {
        records = hand.count
        var clock = DayClock(fallback: days.timeZone)
        var perDay: [String: Int] = [:]
        var writtenOn = Set<Int>()
        for row in hand {
            if !row.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { notes += 1 }
            if row.amount == 1 { oneDollar += 1 }
            perDay[row.occurredOn, default: 0] += 1
            // 用記下那一刻的時區看是哪一天，出國記的也不會算錯天。
            let written = clock.number(of: row.createdAt, zone: row.timeZone)
            writtenOn.insert(written)
            if let dated = clock.number(of: row.occurredOn), written > dated { backfilled += 1 }
        }
        busiestDay = perDay.values.max() ?? 0
        recordDays = writtenOn.count
        if let first = writtenOn.min(), let now = clock.number(of: today) {
            daysSinceFirst = max(0, now - first)
        }
    }

    /// 自己加的、還沒刪的分類。內建分類有固定編號，自己加的沒有。
    static func customCategories(in book: CategoryBook) -> Int {
        var ids = Set<UUID>()
        for kind in TxType.allCases {
            for category in book.shown(of: kind) where category.number == nil && !book.isDeleted(category.id) {
                ids.insert(category.id)
            }
            for group in book.hiddenGroups(kind) {
                for category in group.items where category.number == nil {
                    ids.insert(category.id)
                }
            }
        }
        return ids.count
    }

    /// 過完的月份裡，支出沒超過預算的月份數。每本帳各算各的再加起來。
    /// 那個月自己記的支出要有幾筆（AchievementRules.budgetMonthMinRecords）才算：
    /// 訂了預算卻整個月沒記，不能因為「花 0 元」就拿到。
    /// 支出看那個月記的全部（含自動記的固定支出），跟明細頁上的「本月支出」是同一個數字。
    static func monthsWithinBudget(alive: [Txn], budgets: [Budget], today: String) -> Int {
        guard !budgets.isEmpty else { return 0 }
        var spent: [UUID: [String: Int]] = [:]
        var written: [UUID: [String: Int]] = [:]
        for row in alive where row.type == .expense {
            let month = String(row.occurredOn.prefix(7))
            spent[row.ledgerKey, default: [:]][month, default: 0] += row.amount
            if row.fixed == nil { written[row.ledgerKey, default: [:]][month, default: 0] += 1 }
        }
        let thisMonth = String(today.prefix(7))
        var count = 0
        for (ledger, list) in Dictionary(grouping: budgets, by: \.ledgerKey) {
            for (month, total) in spent[ledger] ?? [:] where month < thisMonth {
                guard (written[ledger]?[month] ?? 0) >= AchievementRules.budgetMonthMinRecords,
                      let budget = Budget.monthAmount(for: month + "-01", in: list) else { continue }
                if total <= budget { count += 1 }
            }
        }
        return count
    }
}

/// 把「哪一天」換成從 1970-01-01 起算的第幾天，才能直接相減、比先後。
/// 不用 Calendar：紀錄幾千筆時每筆問一次 Calendar 太慢，這裡只有加減乘除。
struct DayClock {
    private let fallback: TimeZone
    private var zones: [String: TimeZone] = [:]
    private var numbers: [String: Int] = [:]

    init(fallback: TimeZone) {
        self.fallback = fallback
    }

    /// 某個時間點在那個時區是第幾天。時區認不得就用手機現在的。
    mutating func number(of date: Date, zone id: String) -> Int {
        let zone: TimeZone
        if let saved = zones[id] {
            zone = saved
        } else {
            zone = TimeZone(identifier: id) ?? fallback
            zones[id] = zone
        }
        let seconds = date.timeIntervalSince1970 + Double(zone.secondsFromGMT(for: date))
        return Int((seconds / 86400).rounded(.down))
    }

    /// yyyy-MM-dd 是第幾天。格式不對回傳 nil。
    mutating func number(of day: String) -> Int? {
        if let saved = numbers[day] { return saved }
        guard let made = Self.civil(day) else { return nil }
        numbers[day] = made
        return made
    }

    /// 西元年月日換成天數（Howard Hinnant 的 days_from_civil）。
    static func civil(_ day: String) -> Int? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        let month = parts[1]
        let year = month <= 2 ? parts[0] - 1 : parts[0]
        let era = (year >= 0 ? year : year - 399) / 400
        let yearOfEra = year - era * 400
        let shifted = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * shifted + 2) / 5 + parts[2] - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }
}

/// 拿到了沒、進度多少。都是純函式。
public enum AchievementRules {
    /// 「沒超出預算的月份」那個月至少要自己記幾筆支出。跟分析頁「一個月至少幾筆才拿來比」同一個數字。
    public static let budgetMonthMinRecords = Analysis.minRecords

    /// 現在數到多少（沒有上限）。
    public static func value(of achievement: Achievement, in snapshot: AchievementSnapshot) -> Int {
        snapshot.value(achievement.metric)
    }

    /// 進度，夾在 0 到門檻之間。畫面上寫「42／100」用這個。
    public static func progress(of achievement: Achievement, in snapshot: AchievementSnapshot) -> Int {
        min(achievement.goal, max(0, value(of: achievement, in: snapshot)))
    }

    public static func isReached(_ achievement: Achievement, in snapshot: AchievementSnapshot) -> Bool {
        value(of: achievement, in: snapshot) >= achievement.goal
    }

    /// 進度環畫多少（0 到 1）。累積型、不是秘密的才有；做過一次就算的、秘密的是 nil。
    public static func ring(of achievement: Achievement, in snapshot: AchievementSnapshot) -> Double? {
        guard achievement.isCumulative, !achievement.secret else { return nil }
        return Double(progress(of: achievement, in: snapshot)) / Double(achievement.goal)
    }

    /// 這次新拿到的：還沒拿過、數字到了門檻。unlocked 是代號 → 拿到那天。
    public static func newlyReached(_ snapshot: AchievementSnapshot, unlocked: [String: String]) -> [Achievement] {
        Achievement.all.filter { unlocked[$0.id] == nil && isReached($0, in: snapshot) }
    }

    /// 把新拿到的記上日期。拿到的不收回：之後刪了紀錄、數字掉回門檻以下也留著。
    public static func unlocking(
        _ snapshot: AchievementSnapshot, unlocked: [String: String], on day: String
    ) -> (unlocked: [String: String], newly: [Achievement]) {
        let newly = newlyReached(snapshot, unlocked: unlocked)
        var result = unlocked
        for achievement in newly {
            result[achievement.id] = day
        }
        return (result, newly)
    }
}
