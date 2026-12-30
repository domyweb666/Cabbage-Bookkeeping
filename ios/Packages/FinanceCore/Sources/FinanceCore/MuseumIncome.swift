import Foundation

// 經營水族館的人氣和門票：一缸的人氣、全館的稱號（專精）和裝修加成、今天來誰、換日、收門票。
// 隔壁缸不再互相加減（2026-12-27 拿掉）。飼料、水電和結算單在 MuseumCosts.swift。

/// 一缸的人氣是怎麼來的。
public struct MuseumScore: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        /// 有兩種以上喜歡這裡的魚。
        case mix
    }

    /// 魚加起來多少。
    public let base: Int
    public let reasons: [Reason]
    /// 加減之後的人氣，也就是有記帳那天賣幾張票。
    public let popularity: Int
}

/// 專精：全館同一種缸最多的是哪一種、有幾個、有沒有稱號。
public struct MuseumSpec: Hashable, Sendable {
    /// 最多的那一種。一樣多拿排前面的，一缸都沒有是海藻林。
    public let kind: MuseumKind
    public let count: Int
    /// 全館門票多百分之幾。0 是還沒有稱號。
    public let percent: Int
    /// 再多幾個同種的缸，加成會到下一級。已經最高是 nil。
    public let moreForNext: Int?
    /// 到下一級是百分之幾。已經最高是 nil。
    public let nextPercent: Int?

    /// 有稱號了（「海藻林專門館」）。
    public var hasTitle: Bool { percent > 0 }
}

/// 全館人氣是怎麼來的。total 就是有記帳那天（招牌缸沒對上客人時）賣幾張票。
public struct MuseumPopularity: Hashable, Sendable {
    /// 每一缸加起來。
    public let tanks: Int
    public let spec: MuseumSpec
    /// 稱號多的。
    public let specExtra: Int
    /// 裝修多的。
    public let refitExtra: Int

    public var total: Int { tanks + specExtra + refitExtra }
}

/// 今天會賣幾張票，還沒扣開銷。扣完剩多少看 MuseumBill。
public struct MuseumTakings: Hashable, Sendable {
    /// 每一缸加起來。
    public let base: Int
    /// 招牌缸對上今天的客人，多賣的。
    public let bonus: Int
    /// 稱號和裝修多賣的。
    public let extra: Int
    /// 售票亭多賣的。
    public let booth: Int
    /// 導覽員多帶客人去看別的缸，多賣的。
    public let guide: Int
    /// 售票員多賣的。
    public let clerk: Int
    /// 導覽板多賣的：對上客人的那幾缸（招牌缸、導覽員帶去的），每一缸多賣的那一份再多一截。
    public let board: Int
    /// 表演池特展日多賣的。不是特展日、沒有表演池是 0。
    public let show: Int

    init(
        base: Int, bonus: Int, extra: Int, booth: Int = 0, guide: Int = 0, clerk: Int = 0, board: Int = 0,
        show: Int = 0
    ) {
        self.base = base
        self.bonus = bonus
        self.extra = extra
        self.booth = booth
        self.guide = guide
        self.clerk = clerk
        self.board = board
        self.show = show
    }

    public var total: Int { base + bonus + extra + booth + guide + clerk + board + show }
}

public enum MuseumIncome {
    // MARK: - 人氣

    /// 這一缸的人氣。空的缸位是 nil。
    public static func score(
        at site: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumScore? {
        guard let tank = state.tank(at: site) else { return nil }
        let fish = tank.fish.compactMap { MuseumFish.named($0) }
        let base = fish.reduce(0) { $0 + params.popularity(of: $1.size) }
        var reasons: [MuseumScore.Reason] = []
        if Set(fish.filter { $0.home == tank.kind }.map(\.id)).count >= 2 { reasons.append(.mix) }
        let total = 100 + (reasons.isEmpty ? 0 : params.mixPercent)
        return MuseumScore(base: base, reasons: reasons, popularity: rounded(base * total))
    }

    /// 百分之幾算完四捨五入，剛好一半往上，跟試玩版的 Math.round 一樣。
    static func rounded(_ hundredths: Int) -> Int { max(0, (hundredths + 50) / 100) }

    /// 每個缸位的人氣，空的是 0。
    public static func popularities(_ state: MuseumState, params: MuseumParams = .standard) -> [Int] {
        state.sites.indices.map { score(at: $0, state: state, params: params)?.popularity ?? 0 }
    }

    // MARK: - 稱號、全館人氣

    /// 全館同一種缸有幾個。
    public static func tankCount(of kind: MuseumKind, state: MuseumState) -> Int {
        state.sites.reduce(0) { $0 + ($1?.kind == kind ? 1 : 0) }
    }

    /// 專精看的是同一種缸最多的那一種：3 個 +10%、4 個 +15%、5 個以上 +20%，每個館都算進去。
    public static func spec(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumSpec {
        var best = MuseumKind.food
        var most = 0
        for kind in MuseumKind.allCases {
            let count = tankCount(of: kind, state: state)
            if count > most {
                best = kind
                most = count
            }
        }
        let steps = params.spec.sorted { $0.tanks > $1.tanks }
        let reached = steps.first { most >= $0.tanks }
        let next = steps.last { most < $0.tanks }
        return MuseumSpec(
            kind: best, count: most, percent: reached?.percent ?? 0,
            moreForNext: next.map { $0.tanks - most }, nextPercent: next?.percent
        )
    }

    /// 全館人氣：每一缸加起來，再加稱號和裝修的。
    public static func popularity(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumPopularity {
        let sum = popularities(state, params: params).reduce(0, +)
        let title = spec(state, params: params)
        return MuseumPopularity(
            tanks: sum, spec: title, specExtra: rounded(sum * title.percent),
            refitExtra: rounded(sum * state.refits.count * params.refitPercent)
        )
    }

    // MARK: - 客人

    /// 那天來哪一種客人。同一天永遠一樣；頭兩天固定是校外教學，第一缸最容易對上。
    public static func guest(on day: String, state: MuseumState, days: Days) -> MuseumGuest {
        if let opened = state.openedOn, day <= days.adding(days: 1, to: opened) { return .school }
        let all = MuseumGuest.allCases
        return all[Int(stableHash(day) % UInt64(all.count))]
    }

    /// FNV-1a。Swift 的 hashValue 每次開 app 都不一樣，不能用來決定今天來誰。
    static func stableHash(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return hash
    }

    /// 這種客人想不想看這一缸。空缸沒有人想看。
    public static func wants(
        _ guest: MuseumGuest, tank: MuseumTank, params: MuseumParams = .standard
    ) -> Bool {
        let fish = tank.fish.compactMap { MuseumFish.named($0) }
        guard !fish.isEmpty else { return false }
        switch guest {
        case .school: return Set(fish.map(\.id)).count >= params.schoolSpecies
        case .photo: return fish.contains { $0.size == .large }
        case .date: return tank.hasShip
        }
    }

    /// 招牌缸有沒有對上這種客人。
    public static func starHits(
        _ guest: MuseumGuest, state: MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        guard let tank = state.tank(at: state.star) else { return false }
        return wants(guest, tank: tank, params: params)
    }

    // MARK: - 門票

    /// 現在這樣擺，這種客人來的那天會賣幾張票。不算特展（要算用下面那個）。
    public static func takings(
        _ state: MuseumState, guest: MuseumGuest, params: MuseumParams = .standard
    ) -> MuseumTakings {
        takings(state, guest: guest, show: false, params: params)
    }

    /// 現在這樣擺，這種客人來的那天會賣幾張票。show 是那天是不是特展日（有表演池才有差）。
    public static func takings(
        _ state: MuseumState, guest: MuseumGuest, show: Bool, params: MuseumParams = .standard
    ) -> MuseumTakings {
        let each = popularities(state, params: params)
        let hits = hitSites(guest, state: state, params: params)
        let bonus = hits.contains(state.star) ? each[state.star] : 0
        let guide = hits.reduce(0) { $0 + each[$1] } - bonus
        let board = hits.reduce(0) { $0 + boardExtra(each[$1], state: state, params: params) }
        let all = popularity(state, params: params)
        let extra = all.specExtra + all.refitExtra
        // 售票亭算在全部門票上：每一缸、招牌、導覽員和導覽板多賣的、稱號和裝修都算。
        // 售票員的百分比跟售票亭的先加起來，在同一個數字上算一次；多出來的那一份記在售票員名下。
        let sold = all.tanks + bonus + guide + board + extra
        let percent = params.percent(of: .booth, level: state.boothLevel)
        let booth = rounded(sold * percent)
        let both = rounded(sold * (percent + params.clerkPercent(level: state.duty(of: .clerk))))
        // 特展算在同一個數字上，自己一份，不跟售票亭互乘。
        let extraShow = show ? rounded(sold * params.percent(of: .pool, level: state.poolLevel)) : 0
        return MuseumTakings(
            base: all.tanks, bonus: bonus, extra: extra, booth: booth, guide: guide, clerk: both - booth,
            board: board, show: extraShow
        )
    }

    /// 換日：手上那天過完了，每一缸把那天的門票留著等人來收，回傳一共留了幾張（扣掉開銷之後的實收）。
    /// 稱號、裝修、售票亭、售票員、特展和店多賣的不屬於哪一缸，留在 state.extraDue，收的時候一起收。
    /// 導覽板多賣的跟著對上客人的那幾缸。
    /// 有請售票員的話，換日的時候他會把留著的門票全部收進來（MuseumBill.collected），不用再按收門票。
    /// 有請採購員的話，沒貨的店先補一份再開張。
    /// 只有拿過材料或按過「今天沒花錢」的日子會留；沒記帳的那天休館，什麼都不扣。同一天只算一次，時鐘倒退不算。
    /// 打開 app、跨過半夜都要先叫這個。guest 不給就照日期算，測試可以指定。
    @discardableResult
    public static func settle(
        _ state: inout MuseumState, today: String, days: Days, guest: MuseumGuest? = nil,
        params: MuseumParams = .standard
    ) -> Int {
        settleBill(&state, today: today, days: days, guest: guest, params: params)?.net ?? 0
    }

    /// 跟 settle 一樣換日，回傳那天的結算單。沒有要結算的日子、那天休館都是 nil。
    /// 開銷只從那天賣的門票裡扣，扣到 0 為止：已經留著的、已經收進來的門票都不動。
    /// 每一缸和全館多賣的，照賣的多少各分攤一點開銷，留下來的加起來剛好是實收。
    @discardableResult
    public static func settleBill(
        _ state: inout MuseumState, today: String, days: Days, guest: MuseumGuest? = nil,
        params: MuseumParams = .standard
    ) -> MuseumBill? {
        guard let past = state.today, past.day < today else { return nil }
        state.today = nil
        state.lastDay = past.day
        guard past.isRecorded else { return nil }
        let visitor = guest ?? Self.guest(on: past.day, state: state, days: days)
        // 採購員先補貨，補了的店今天就開張。
        let restocked = MuseumRules.runBuyer(&state, params: params)
        // 這一週第一個開館日是特展日，一週最多一場。休館走不到這裡，整週沒開館就沒有，不會留到下週。
        let show = isShowDay(past.day, state: state, days: days)
        if show { state.showWeek = Reconcile.weekStart(of: past.day, days: days) }
        var bill = slip(state, guest: visitor, show: show, restocked: restocked, params: params)
        let extras = guestExtras(visitor, state: state, params: params)
        // 第 n 份之前一共賣了多少，換成扣完開銷剩多少，前後相減就是這一份留下的。
        var sold = 0
        var kept = 0
        func keep(_ amount: Int) -> Int {
            sold += amount
            let upTo = bill.gross > 0 ? sold * bill.net / bill.gross : 0
            let share = upTo - kept
            kept = upTo
            return share
        }
        for (site, popularity) in popularities(state, params: params).enumerated() {
            state.sites[site]?.due += keep(popularity + extras[site])
        }
        state.extraDue = MuseumLimit.clamp(
            state.extraDue + keep(
                bill.takings.extra + bill.takings.booth + bill.takings.clerk + bill.takings.show + bill.shop
            )
        )
        // 開館而且有貨的店用掉一天份的貨。沒貨的不動，休館走不到這裡。
        for hall in state.lots.indices {
            guard let lot = state.lots[hall], lot.kind.isShop, lot.stock > 0 else { continue }
            state.lots[hall]?.stock -= 1
        }
        if bill.gross > 0 {
            state.note(on: past.day) {
                $0.gross += bill.gross
                $0.shop += bill.shop
                $0.show += bill.takings.show
                $0.feed += bill.feed
                $0.power += bill.power
                $0.salary += bill.salary
                $0.tickets += bill.net
            }
        }
        // 繁殖室：開館日才算天數，到了就生一隻留在繁殖室，等玩家接走。
        if let baby = MuseumRules.breed(&state, params: params) {
            bill.born = baby
            state.note(on: past.day) { $0.born = baby }
        }
        // 售票員上班的日子，把留著的門票都收進來。
        if state.duty(of: .clerk) > 0 {
            bill.collected = state.due
            collect(&state)
        }
        return bill
    }

    /// 收門票，回傳每個缸位各收幾張（空的是 0）。收了才算入帳，沒收的一直留著。
    /// 稱號和裝修多賣的（state.extraDue）也一起入帳，不在回傳的清單裡；要顯示的話收之前先讀。
    @discardableResult
    public static func collect(_ state: inout MuseumState) -> [Int] {
        let each = state.sites.map { $0?.due ?? 0 }
        for site in state.sites.indices {
            state.sites[site]?.due = 0
        }
        state.tickets += each.reduce(0, +) + state.extraDue
        state.extraDue = 0
        return each
    }
}
