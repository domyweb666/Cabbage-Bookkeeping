import Foundation

// 經營水族館的人氣和門票：一缸的人氣、全館的稱號（專精）和裝修加成、今天來誰、換日、收門票。
// 隔壁缸不再互相加減（2026-12-27 拿掉）。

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

/// 今天會賣幾張票。
public struct MuseumTakings: Hashable, Sendable {
    /// 每一缸加起來。
    public let base: Int
    /// 招牌缸對上今天的客人，多賣的。
    public let bonus: Int
    /// 稱號和裝修多賣的。
    public let extra: Int

    public var total: Int { base + bonus + extra }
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
    private static func rounded(_ hundredths: Int) -> Int { max(0, (hundredths + 50) / 100) }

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

    /// 現在這樣擺，這種客人來的那天會賣幾張票。
    public static func takings(
        _ state: MuseumState, guest: MuseumGuest, params: MuseumParams = .standard
    ) -> MuseumTakings {
        let each = popularities(state, params: params)
        let bonus = starHits(guest, state: state, params: params) ? each[state.star] : 0
        let all = popularity(state, params: params)
        return MuseumTakings(base: all.tanks, bonus: bonus, extra: all.specExtra + all.refitExtra)
    }

    /// 換日：手上那天過完了，每一缸把那天的門票留著等人來收，回傳一共留了幾張。
    /// 稱號和裝修多賣的不屬於哪一缸，留在 state.extraDue，收的時候一起收。
    /// 只有拿過材料或按過「今天沒花錢」的日子會留；沒記帳的那天休館，什麼都不扣。同一天只算一次，時鐘倒退不算。
    /// 打開 app、跨過半夜都要先叫這個。guest 不給就照日期算，測試可以指定。
    @discardableResult
    public static func settle(
        _ state: inout MuseumState, today: String, days: Days, guest: MuseumGuest? = nil,
        params: MuseumParams = .standard
    ) -> Int {
        guard let past = state.today, past.day < today else { return 0 }
        state.today = nil
        state.lastDay = past.day
        guard past.isRecorded else { return 0 }
        let visitor = guest ?? Self.guest(on: past.day, state: state, days: days)
        let hit = starHits(visitor, state: state, params: params)
        var total = 0
        for (site, popularity) in popularities(state, params: params).enumerated() {
            let sold = hit && site == state.star ? popularity * 2 : popularity
            state.sites[site]?.due += sold
            total += sold
        }
        let all = popularity(state, params: params)
        let extra = all.specExtra + all.refitExtra
        state.extraDue = MuseumLimit.clamp(state.extraDue + extra)
        total += extra
        if total > 0 { state.note(on: past.day) { $0.tickets += total } }
        return total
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
