import Foundation

// 經營水族館的規則：拿材料、付材料、換材料、修缸、升級、開館、放魚、放造景、搬家。
// 「修缸」在程式裡還是叫 build：壞掉的缸位就是 sites 裡的 nil，修好了才有缸。
// 都是純函式，改的只有傳進來的那份 state。不能做就什麼都不動，回傳 false 或 0。
// 人氣和門票在 MuseumIncome.swift。

/// 記一筆拿到什麼。kind 是 nil 就是自選。
public struct MuseumGain: Hashable, Sendable {
    public let kind: MuseumKind?
    public let count: Int
}

/// 付一次材料會怎麼扣。
public struct MuseumPayment: Hashable, Sendable {
    /// 四種材料各扣幾份。
    public internal(set) var use = MuseumMats()
    /// 扣幾份自選。
    public internal(set) var free = 0
    /// 還差幾份。0 才付得起。
    public internal(set) var short = 0
}

public enum MuseumRules {
    // MARK: - 記帳拿材料

    /// 內建分類的對照。自己新增的分類、收入、認不得的都是 nil（自選）。
    /// App 如果要讓自己新增的分類也對到材料，傳自己的 kindOf 就好。
    public static func builtInKind(of row: Txn) -> MuseumKind? {
        guard row.type == .expense, let category = Categories.find(row.categoryId) else { return nil }
        return MuseumKind(group: category.group)
    }

    /// 今天自己記的、還在的紀錄，照記下的先後。
    /// 跟飼料同一套：看的是「今天打開來記」，不是紀錄填的日期；固定支出自動記的不算。
    /// 對帳補差額那一筆也不算，對帳本來就另外給材料。
    static func entries(
        writtenOn today: String, transactions: [Txn], reconciliations: [Reconciliation], days: Days
    ) -> [Txn] {
        guard let noon = days.date(of: today) else { return [] }
        let adjustments = Set(reconciliations.compactMap(\.adjustmentId))
        let rows = transactions.filter { row in
            guard row.deletedAt == nil, row.fixed == nil, !adjustments.contains(row.id) else { return false }
            // 先用時間差篩掉不可能是今天的，剩下的才問日曆，紀錄很多時才不會慢。
            guard abs(row.createdAt.timeIntervalSince(noon)) < 129_600 else { return false }
            return days.day(of: row.createdAt) == today
        }
        // 同一瞬間記的用編號分先後，每次重跑順序才會一樣。
        return rows.sorted {
            ($0.createdAt, $0.id.uuidString) < ($1.createdAt, $1.id.uuidString)
        }
    }

    /// 照今天記了幾筆發材料，回傳這次新拿到的（可能是空的）。記完一筆、打開 app 都可以叫，重跑不會多發。
    /// 會先把前一個有記帳的日子結算掉。
    @discardableResult
    public static func creditEntries(
        _ state: inout MuseumState, today: String, transactions: [Txn], reconciliations: [Reconciliation] = [],
        days: Days, params: MuseumParams = .standard, kindOf: (Txn) -> MuseumKind? = MuseumRules.builtInKind(of:)
    ) -> [MuseumGain] {
        MuseumIncome.settle(&state, today: today, days: days, params: params)
        guard var day = openDay(state, today: today), !day.noSpend else { return [] }
        let rows = entries(writtenOn: today, transactions: transactions, reconciliations: reconciliations, days: days)
        let last = min(rows.count, params.perEntry.count)
        guard day.credited < last else { return [] }
        var gains: [MuseumGain] = []
        for index in day.credited..<last {
            let gain = MuseumGain(kind: kindOf(rows[index]), count: params.perEntry[index])
            if let kind = gain.kind {
                state.mats[kind] += gain.count
            } else {
                state.free += gain.count
            }
            state.note(on: today) { $0.add(gain) }
            gains.append(gain)
        }
        day.credited = last
        state.today = day
        return gains
    }

    /// 按了「今天沒花錢」，回傳拿到幾份自選。今天已經因為記帳拿過、或按過了，是 0。
    /// 先叫過 creditEntries 再叫這個，今天記過的才認得出來。
    @discardableResult
    public static func creditNoSpend(
        _ state: inout MuseumState, today: String, days: Days, params: MuseumParams = .standard
    ) -> Int {
        MuseumIncome.settle(&state, today: today, days: days, params: params)
        guard var day = openDay(state, today: today), !day.isRecorded else { return 0 }
        day.noSpend = true
        state.today = day
        state.free += params.noSpend
        state.note(on: today) {
            $0.noSpend = true
            $0.free += params.noSpend
        }
        return params.noSpend
    }

    /// 今天那一份。日期不對、比結算過的或手上那天還早（時鐘倒退）是 nil。
    private static func openDay(_ state: MuseumState, today: String) -> MuseumDay? {
        guard today > (state.lastDay ?? "") else { return nil }
        guard let current = state.today else { return MuseumDay(day: today) }
        return current.day == today ? current : nil
    }

    /// 對帳完成：這一週第一次才給，回傳拿到幾份自選。只往後算，日期倒退不會多拿。
    @discardableResult
    public static func creditReconcile(
        _ state: inout MuseumState, day: String, days: Days, params: MuseumParams = .standard
    ) -> Int {
        let week = Reconcile.weekStart(of: day, days: days)
        guard week > (state.lastReconcileWeek ?? "") else { return 0 }
        state.lastReconcileWeek = week
        state.free += params.reconcile
        state.note(on: day) { $0.free += params.reconcile }
        return params.reconcile
    }

    /// 月結：同一個月只給一次，還沒過完的月份不給。回傳拿到幾份自選。
    /// 哪個月可以結由 MonthClose.pending 決定。
    @discardableResult
    public static func creditMonthClose(
        _ state: inout MuseumState, month: String, on day: String, params: MuseumParams = .standard
    ) -> Int {
        let key = AquariumMonths.key(month)
        guard key < AquariumMonths.key(day), !state.closedMonths.contains(key) else { return 0 }
        state.closedMonths.append(key)
        state.free += params.monthClose
        state.note(on: day) { $0.free += params.monthClose }
        return params.monthClose
    }

    // MARK: - 付材料

    /// 要 count 份 kind，會怎麼扣：先用同一種，再用自選。別種不會自動拿去換，要換自己換（swap）。
    /// kind 是 nil 哪一種都收，先從最多的拿，不夠才用自選。
    /// fills 是 false 就只收同一種，不用自選補，缺的都算在 short。kind 是 nil 時不受影響。
    public static func payment(
        _ count: Int, of kind: MuseumKind?, from state: MuseumState, fills: Bool = true
    ) -> MuseumPayment {
        var left = state.mats
        var result = MuseumPayment()
        var need = count
        func take(_ kind: MuseumKind, _ amount: Int) {
            left[kind] -= amount
            result.use[kind] += amount
        }
        if let kind {
            let own = min(left[kind], need)
            take(kind, own)
            need -= own
        } else {
            while need > 0, let most = mostHeld(left), left[most] > 0 {
                take(most, 1)
                need -= 1
            }
        }
        if kind != nil, !fills {
            result.short = need
            return result
        }
        result.free = min(state.free, need)
        need -= result.free
        result.short = need
        return result
    }

    /// 最多的那一種。一樣多時拿排前面的。
    private static func mostHeld(_ mats: MuseumMats) -> MuseumKind? {
        var best: MuseumKind?
        for kind in MuseumKind.allCases {
            if let held = best, mats[held] >= mats[kind] { continue }
            best = kind
        }
        return best
    }

    // MARK: - 換材料

    /// 這一種夠不夠換一份自選（3 份換 1 份）。
    public static func canSwap(_ kind: MuseumKind, state: MuseumState, params: MuseumParams = .standard) -> Bool {
        state.mats[kind] >= params.swap
    }

    /// 拿 3 份同一種換 1 份自選。不夠就不動。
    @discardableResult
    public static func swap(_ kind: MuseumKind, state: inout MuseumState, params: MuseumParams = .standard) -> Bool {
        guard canSwap(kind, state: state, params: params) else { return false }
        state.mats[kind] -= params.swap
        state.free += 1
        return true
    }

    /// 付得起就扣掉，付不起什麼都不動。
    private static func pay(
        _ price: MuseumPrice, of kind: MuseumKind?, from state: inout MuseumState, fills: Bool = true,
        params: MuseumParams
    ) -> Bool {
        let plan = payment(price.materials, of: kind, from: state, fills: fills)
        guard plan.short == 0, state.tickets >= price.tickets else { return false }
        for each in MuseumKind.allCases {
            state.mats[each] -= plan.use[each]
        }
        state.free -= plan.free
        state.tickets -= price.tickets
        return true
    }

    // MARK: - 修缸、升級、開館

    /// 這個缸位在第幾館（0 是淺海館）。
    public static func hall(ofSite site: Int, params: MuseumParams = .standard) -> Int {
        site / params.sitesPerHall
    }

    /// 修這個缸位要多少。已經修好了、那一館還沒開是 nil。
    public static func buildPrice(
        at site: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard state.sites.indices.contains(site), state.sites[site] == nil else { return nil }
        let tickets = params.halls[hall(ofSite: site, params: params)].tankTickets
        return MuseumPrice(materials: params.tankMaterials, tickets: tickets)
    }

    /// 把這個壞掉的缸修成 kind 那一種。fills 是 false 就只付同一種材料，不夠就不修（見 payment）。
    @discardableResult
    public static func build(
        _ kind: MuseumKind, at site: Int, state: inout MuseumState, fills: Bool = true,
        params: MuseumParams = .standard
    ) -> Bool {
        guard let price = buildPrice(at: site, state: state, params: params),
              pay(price, of: kind, from: &state, fills: fills, params: params) else { return false }
        state.sites[site] = MuseumTank(kind: kind, hall: hall(ofSite: site, params: params))
        return true
    }

    /// 這缸下一次升級要多少，看當初蓋在第幾館。沒有缸、滿級是 nil。
    public static func upgradePrice(
        at site: Int, state: MuseumState, params: MuseumParams = .standard
    ) -> MuseumPrice? {
        guard let tank = state.tank(at: site), params.upgradeMaterials.indices.contains(tank.level) else { return nil }
        return MuseumPrice(
            materials: params.upgradeMaterials[tank.level], tickets: params.upgradeTickets[tank.level][tank.hall]
        )
    }

    /// 變大一次。fills 是 false 就只付同一種材料，不夠就不動（見 payment）。
    @discardableResult
    public static func upgrade(
        at site: Int, state: inout MuseumState, fills: Bool = true, params: MuseumParams = .standard
    ) -> Bool {
        guard let price = upgradePrice(at: site, state: state, params: params), let tank = state.tank(at: site),
              pay(price, of: tank.kind, from: &state, fills: fills, params: params) else { return false }
        state.sites[site]?.level += 1
        return true
    }

    /// 下一個館要幾張門票。開館不收材料，materials 一定是 0。五個館都開了是 nil。
    public static func nextHallPrice(_ state: MuseumState, params: MuseumParams = .standard) -> MuseumPrice? {
        guard params.halls.indices.contains(state.halls) else { return nil }
        return MuseumPrice(materials: 0, tickets: params.halls[state.halls].tickets)
    }

    /// 下一個館要幾星才能開。五個館都開了是 nil。
    public static func nextHallStars(_ state: MuseumState, params: MuseumParams = .standard) -> Int? {
        params.halls.indices.contains(state.halls) ? params.halls[state.halls].stars : nil
    }

    /// 星等到了、門票也夠。
    public static func canOpenHall(_ state: MuseumState, params: MuseumParams = .standard) -> Bool {
        guard let price = nextHallPrice(state, params: params),
              let stars = nextHallStars(state, params: params) else { return false }
        return MuseumTakeover.stars(state, params: params) >= stars && state.tickets >= price.tickets
    }

    @discardableResult
    public static func openHall(_ state: inout MuseumState, params: MuseumParams = .standard) -> Bool {
        guard canOpenHall(state, params: params), let price = nextHallPrice(state, params: params),
              pay(price, of: nil, from: &state, params: params) else { return false }
        state.halls += 1
        state.sites += Array(repeating: nil, count: params.sitesPerHall)
        return true
    }

    // MARK: - 魚

    /// 這缸還有幾格。認不得的魚算 1 格，之後更新 app 認得了才不會一下子爆滿。
    public static func room(in tank: MuseumTank, params: MuseumParams = .standard) -> Int {
        let used = tank.fish.reduce(0) { $0 + (MuseumFish.named($1)?.size.slots ?? 1) }
        return max(0, params.capacity[tank.level] - used)
    }

    /// 現在買不買得到（不看門票夠不夠）。met 是遇到過的記帳小魚（MuseumFish.littleID）。
    public static func isOnSale(
        _ fish: MuseumFish, state: MuseumState, met: Set<String> = [], params: MuseumParams = .standard
    ) -> Bool {
        switch fish.source {
        case .shop: return true
        case .lastHall: return state.halls >= params.halls.count
        case .met: return met.contains(fish.id)
        }
    }

    /// 放一條魚：收起來的先用、不用門票，沒有才買。沒位子、買不到、門票不夠都不動。
    @discardableResult
    public static func addFish(
        _ id: String, to site: Int, state: inout MuseumState, met: Set<String> = [], params: MuseumParams = .standard
    ) -> Bool {
        guard let tank = state.tank(at: site), let fish = MuseumFish.named(id),
              room(in: tank, params: params) >= fish.size.slots else { return false }
        if let stored = state.store.firstIndex(of: id) {
            state.store.remove(at: stored)
        } else {
            let cost = params.tickets(for: fish.size)
            guard isOnSale(fish, state: state, met: met, params: params), state.tickets >= cost else { return false }
            state.tickets -= cost
        }
        state.sites[site]?.fish.append(id)
        return true
    }

    /// 把這缸的第 index 條魚收起來。
    @discardableResult
    public static func takeFish(at index: Int, from site: Int, state: inout MuseumState) -> Bool {
        guard let tank = state.tank(at: site), tank.fish.indices.contains(index) else { return false }
        state.sites[site]?.fish.remove(at: index)
        state.store.append(tank.fish[index])
        return true
    }

    // MARK: - 造景

    /// 這缸放得下幾個造景，沉船也算一個。變大一次多一個。
    public static func decorRoom(_ tank: MuseumTank) -> Int { tank.level + 1 }

    /// 這缸放了幾個造景，沉船也算。
    public static func decorUsed(_ tank: MuseumTank) -> Int { tank.decor.count + (tank.hasShip ? 1 : 0) }

    /// 放一個造景要幾張門票，有收著的是 0。不認得的代號是 nil。
    public static func decorCost(
        _ id: String, _ state: MuseumState, params: MuseumParams = .standard
    ) -> Int? {
        if id == Decor.shipID { return shipCost(state, params: params) }
        guard let cost = params.decorTickets[id] else { return nil }
        return (state.decorStock[id] ?? 0) > 0 ? 0 : cost
    }

    /// 放一個造景：收著的先用、不用門票，沒有才買。同一種一缸只能放一個。
    /// 已經有了、放不下、門票不夠都不動。
    @discardableResult
    public static func addDecor(
        _ id: String, to site: Int, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        if id == Decor.shipID { return addShip(to: site, state: &state, params: params) }
        guard let tank = state.tank(at: site), !tank.decor.contains(id), decorUsed(tank) < decorRoom(tank),
              let cost = decorCost(id, state, params: params), state.tickets >= cost else { return false }
        if let stored = state.decorStock[id], stored > 0 {
            state.decorStock[id] = stored > 1 ? stored - 1 : nil
        }
        state.tickets -= cost
        state.sites[site]?.decor.append(id)
        return true
    }

    /// 把這缸的一個造景收起來，留著下次放。後面的往前遞補位置。
    @discardableResult
    public static func takeDecor(_ id: String, from site: Int, state: inout MuseumState) -> Bool {
        guard let tank = state.tank(at: site) else { return false }
        if id == Decor.shipID {
            guard tank.hasShip else { return false }
            state.sites[site]?.hasShip = false
            state.freeShips += 1
            return true
        }
        guard let index = tank.decor.firstIndex(of: id) else { return false }
        state.sites[site]?.decor.remove(at: index)
        state.decorStock[id, default: 0] += 1
        return true
    }

    /// 放一艘沉船要幾張門票。以前買過的、收起來的免費。
    public static func shipCost(_ state: MuseumState, params: MuseumParams = .standard) -> Int {
        state.freeShips > 0 ? 0 : params.shipTickets
    }

    /// 放沉船，一缸一艘，也占一個造景的位子。
    @discardableResult
    public static func addShip(
        to site: Int, state: inout MuseumState, params: MuseumParams = .standard
    ) -> Bool {
        let cost = shipCost(state, params: params)
        guard let tank = state.tank(at: site), !tank.hasShip, decorUsed(tank) < decorRoom(tank),
              state.tickets >= cost else { return false }
        if state.freeShips > 0 { state.freeShips -= 1 }
        state.tickets -= cost
        state.sites[site]?.hasShip = true
        return true
    }

    // MARK: - 搬家、招牌

    /// 兩個缸位對調，免費，可以跨館、可以搬去空位。招牌、造景和還沒收的門票跟著缸走。
    @discardableResult
    public static func move(from first: Int, to second: Int, state: inout MuseumState) -> Bool {
        guard first != second, state.sites.indices.contains(first), state.sites.indices.contains(second) else {
            return false
        }
        state.sites.swapAt(first, second)
        if state.star == first {
            state.star = second
        } else if state.star == second {
            state.star = first
        }
        return true
    }

    /// 選今天的招牌缸。空的缸位不能選。
    @discardableResult
    public static func setStar(_ site: Int, state: inout MuseumState) -> Bool {
        guard state.tank(at: site) != nil else { return false }
        state.star = site
        return true
    }
}
