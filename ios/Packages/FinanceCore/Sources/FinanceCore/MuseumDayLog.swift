import Foundation

// 每天的營業紀錄：那天拿到哪些材料、賣了幾張門票、扣了多少開銷。帳本每天的標頭和結算單要用。
// 只記不算，沒有一條規則會讀它。寫入的地方是發材料的 MuseumRules 和換日的 MuseumIncome.settle。

/// 一天拿到什麼。什麼都沒拿到的日子沒有這一筆。
public struct MuseumDayLog: Codable, Hashable, Sendable {
    /// yyyy-MM-dd
    public let day: String
    /// 那天拿到的四種材料。
    public internal(set) var mats: MuseumMats
    /// 那天拿到的自選材料：記帳、今天沒花錢、對帳、月結都算。
    public internal(set) var free: Int
    /// 按過「今天沒花錢」。
    public internal(set) var noSpend: Bool
    /// 那天實收幾張門票：賣的扣掉開銷。隔天換日才會有，收了沒都一樣。
    public internal(set) var tickets: Int
    /// 那天一共賣了幾張（門票加店賣的），還沒扣開銷。有開銷之前的紀錄跟 tickets 一樣。
    public internal(set) var gross: Int
    /// gross 裡面店和休息區多賣的。有空地之前的紀錄是 0。
    public internal(set) var shop: Int
    /// 那天扣的飼料。
    public internal(set) var feed: Int
    /// 那天扣的水電。
    public internal(set) var power: Int
    /// 那天扣的薪水。有員工之前的紀錄是 0。
    public internal(set) var salary: Int
    /// gross 裡面特展多賣的。不是特展日、有表演池之前的紀錄是 0。
    public internal(set) var show: Int
    /// 繁殖室那天生的小魚（MuseumFish.id）。沒生是 nil。
    public internal(set) var born: String?

    /// 那天扣的開銷加起來。
    public var costs: Int { feed + power + salary }

    /// gross 不給就是沒有開銷的一天，跟 tickets 一樣。
    init(
        day: String, mats: MuseumMats = MuseumMats(), free: Int = 0, noSpend: Bool = false, tickets: Int = 0,
        gross: Int? = nil, feed: Int = 0, power: Int = 0, shop: Int = 0, salary: Int = 0, show: Int = 0,
        born: String? = nil
    ) {
        self.day = day
        self.mats = mats
        self.free = free
        self.noSpend = noSpend
        self.tickets = tickets
        self.gross = gross ?? tickets
        self.shop = shop
        self.feed = feed
        self.power = power
        self.salary = salary
        self.show = show
        self.born = born
    }

    private enum CodingKeys: String, CodingKey {
        case day, mats, free, noSpend, tickets, gross, feed, power, shop, salary, show, born
    }

    /// 日子一定要有，其他的讀不懂就當沒有。
    public init(from decoder: Decoder) throws {
        let box = try decoder.container(keyedBy: CodingKeys.self)
        day = try box.decode(String.self, forKey: .day)
        mats = (try? box.decode(MuseumMats.self, forKey: .mats)) ?? MuseumMats()
        free = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .free)) ?? 0)
        noSpend = (try? box.decode(Bool.self, forKey: .noSpend)) ?? false
        tickets = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .tickets)) ?? 0)
        // 有開銷之前存的紀錄沒有這三欄：那時候賣多少就收多少。
        gross = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .gross)) ?? tickets)
        shop = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .shop)) ?? 0)
        feed = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .feed)) ?? 0)
        power = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .power)) ?? 0)
        salary = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .salary)) ?? 0)
        show = MuseumLimit.clamp((try? box.decode(Int.self, forKey: .show)) ?? 0)
        born = try? box.decode(String.self, forKey: .born)
    }
}

extension MuseumDayLog {
    /// 最多留幾天，再多就丟最舊的。
    static let limit = 400

    /// 照日子排好，同一天只留第一筆，太多就丟最舊的。
    static func tidy(_ logs: [MuseumDayLog]) -> [MuseumDayLog] {
        var seen: Set<String> = []
        let single = logs.filter { seen.insert($0.day).inserted }
        return Array(single.sorted { $0.day < $1.day }.suffix(limit))
    }

    mutating func add(_ gain: MuseumGain) {
        if let kind = gain.kind {
            mats[kind] += gain.count
        } else {
            free += gain.count
        }
    }
}

extension MuseumState {
    /// 改那一天的紀錄，還沒有就先開一筆。
    mutating func note(on day: String, _ change: (inout MuseumDayLog) -> Void) {
        // 幾乎都是最後一筆，從後面找。
        if let index = log.lastIndex(where: { $0.day == day }) {
            change(&log[index])
            return
        }
        var entry = MuseumDayLog(day: day)
        change(&entry)
        log = MuseumDayLog.tidy(log + [entry])
    }
}
