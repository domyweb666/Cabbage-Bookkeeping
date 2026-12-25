import Foundation

// 經營水族館的人氣和門票：排缸加減、今天來誰、換日、收門票。

/// 一缸的人氣是怎麼來的。
public struct MuseumScore: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        /// 有兩種以上喜歡這裡的魚。
        case mix
        /// 隔壁是不同種的缸。兩邊都是就有兩個。
        case different
        /// 隔壁是同一種缸。
        case same
    }

    /// 魚加起來多少。
    public let base: Int
    public let reasons: [Reason]
    /// 加減之後的人氣，也就是有記帳那天賣幾張票。
    public let popularity: Int
}

/// 今天會賣幾張票。
public struct MuseumTakings: Hashable, Sendable {
    public let base: Int
    /// 招牌缸對上今天的客人，多賣的。
    public let bonus: Int

    public var total: Int { base + bonus }
}

public enum MuseumIncome {
    // MARK: - 人氣

    /// 同一館裡左右隔壁有缸的缸位。
    private static func neighbors(of site: Int, state: MuseumState, params: MuseumParams) -> [MuseumTank] {
        [site - 1, site + 1].compactMap { other in
            guard other >= 0, other / params.sitesPerHall == site / params.sitesPerHall else { return nil }
            return state.tank(at: other)
        }
    }

    private static func percent(_ reason: MuseumScore.Reason, params: MuseumParams) -> Int {
        switch reason {
        case .mix: return params.mixPercent
        case .different: return params.differentPercent
        case .same: return params.samePercent
        }
    }

    /// 在這個缸位放這種缸，隔壁會帶來百分之幾的加減。蓋之前、搬之前拿來預覽。
    public static func neighborPercent(
        for kind: MuseumKind, at site: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> Int {
        neighbors(of: site, state: state, params: params).reduce(0) {
            $0 + percent($1.kind == kind ? .same : .different, params: params)
        }
    }

    /// 這一缸的人氣。空的缸位是 nil。
    public static func score(
        at site: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumScore? {
        guard let tank = state.tank(at: site) else { return nil }
        let fish = tank.fish.compactMap { MuseumFish.named($0) }
        let base = fish.reduce(0) { $0 + params.popularity(of: $1.size) }
        var reasons: [MuseumScore.Reason] = []
        if Set(fish.filter { $0.home == tank.kind }.map(\.id)).count >= 2 { reasons.append(.mix) }
        for other in neighbors(of: site, state: state, params: params) {
            reasons.append(other.kind == tank.kind ? .same : .different)
        }
        let total = reasons.reduce(100) { $0 + percent($1, params: params) }
        // 四捨五入，剛好一半往上，跟 rules.js 的 Math.round 一樣。
        return MuseumScore(base: base, reasons: reasons, popularity: max(0, (base * total + 50) / 100))
    }

    /// 每個缸位的人氣，空的是 0。
    public static func popularities(_ state: MuseumState, params: MuseumParams = .standard) -> [Int] {
        state.sites.indices.map { score(at: $0, state: state, params: params)?.popularity ?? 0 }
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
        return MuseumTakings(base: each.reduce(0, +), bonus: bonus)
    }

    /// 換日：手上那天過完了，每一缸把那天的門票留著等人來收，回傳一共留了幾張。
    /// 只有拿過材料或按過「今天沒花錢」的日子會留；中間沒開 app 的日子沒有。同一天只算一次，時鐘倒退不算。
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
        if total > 0 { state.note(on: past.day) { $0.tickets += total } }
        return total
    }

    /// 收門票，回傳每個缸位各收幾張（空的是 0）。收了才算入帳，沒收的一直留著。
    @discardableResult
    public static func collect(_ state: inout MuseumState) -> [Int] {
        let each = state.sites.map { $0?.due ?? 0 }
        for site in state.sites.indices {
            state.sites[site]?.due = 0
        }
        state.tickets += each.reduce(0, +)
        return each
    }
}
