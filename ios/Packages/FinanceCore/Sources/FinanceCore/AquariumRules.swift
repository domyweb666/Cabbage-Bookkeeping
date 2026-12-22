import Foundation

// 水族館的規則：飼料、珍珠、開缸、造景、調缸、深度。都是純函式，改的只有傳進來的那份 state。
// 晚上誰來在 AquariumNight.swift，月結在 AquariumMonth.swift。

/// 為什麼現在不能開這個缸。
public enum TankOpenProblem: Hashable, Sendable {
    /// 已經打開了。
    case alreadyOpen
    /// 還沒有固定支出（固定缸）、還沒開始存錢（儲蓄深海）。
    case unavailable
    /// 珍珠不夠，還差多少。
    case notEnoughPearls(short: Int)
}

/// 為什麼現在不能買這個造景。
public enum DecorBuyProblem: Hashable, Sendable {
    /// 已經買了。
    case alreadyBought
    /// 珍珠不夠，還差多少。
    case notEnoughPearls(short: Int)
}

public enum AquariumRules {
    // MARK: - 開始、珍珠、飼料

    /// 水族館第一次打開：記下開始那天。已經開始過就不動。
    public static func start(_ state: inout AquariumState, on day: String) {
        guard state.startedOn == nil else { return }
        state.startedOn = day
    }

    /// 對帳完成時叫：這一週還沒拿過就給珍珠，回傳拿到幾顆（0 或 params.pearlsPerReconcile）。
    /// 還沒開始（startedOn == nil）回 0。
    /// 只往後算：拿過的那一週、和它以前的週都不再給（換時區讓日期倒退也不會多拿）。
    @discardableResult
    public static func creditReconcile(
        _ state: inout AquariumState, day: String, days: Days, params: AquariumParams = .standard
    ) -> Int {
        guard state.hasStarted else { return 0 }
        let week = Reconcile.weekStart(of: day, days: days)
        if let last = state.lastPearlWeek, last >= week { return 0 }
        state.lastPearlWeek = week
        state.pearlsEarned += params.pearlsPerReconcile
        return params.pearlsPerReconcile
    }

    /// 飼料：已經開始、今天還沒有、今天有自己記的還在的紀錄，今晚就有飼料。剛拿到回傳 true。
    /// 「自己記的」不含固定支出自動記的；看的是「今天打開來記」，不是紀錄填的日期。
    /// 按天算不按筆：記一筆和記十筆、花十元和花一萬，都是一晚。
    /// 換日時要先算完昨晚（AquariumNight.settle）再叫這個，不然昨晚會被今天蓋掉。
    @discardableResult
    public static func feed(_ state: inout AquariumState, today: String, transactions: [Txn], days: Days) -> Bool {
        guard canFeed(state, today: today), let noon = days.date(of: today) else { return false }
        // 先用時間差篩掉不可能是今天的（離今天中午超過 36 小時），剩下的才問是哪一天。
        let wroteToday = transactions.contains { row in
            guard row.deletedAt == nil, row.fixed == nil else { return false }
            guard abs(row.createdAt.timeIntervalSince(noon)) < 129_600 else { return false }
            return days.day(of: row.createdAt) == today
        }
        guard wroteToday else { return false }
        state.lastFedDay = today
        return true
    }

    /// 按了「今天沒花錢」：今晚照樣有飼料。今天已經有了、還沒開始都回 false。
    @discardableResult
    public static func feedWithoutSpending(_ state: inout AquariumState, today: String) -> Bool {
        guard canFeed(state, today: today) else { return false }
        state.lastFedDay = today
        return true
    }

    /// 只往後算：換時區讓日期倒退也不會多一晚。
    private static func canFeed(_ state: AquariumState, today: String) -> Bool {
        guard state.hasStarted else { return false }
        return (state.lastFedDay ?? "") < today
    }

    // MARK: - 開缸

    /// 現在能不能開這個缸。available：固定缸是「有還在用的固定支出」，儲蓄深海是「有進行中的存錢」，由 App 傳進來
    /// （Tanks.isAvailable 可以算）。能開是 nil。
    public static func openProblem(
        _ tank: SpecialTank, state: AquariumState, available: Bool, params: AquariumParams = .standard
    ) -> TankOpenProblem? {
        if state.opened[tank.rawValue] != nil { return .alreadyOpen }
        if !available { return .unavailable }
        if state.pearls < params.tankCost { return .notEnoughPearls(short: params.tankCost - state.pearls) }
        return nil
    }

    /// 用珍珠打開。不能開就什麼都不動，回傳 false。
    @discardableResult
    public static func open(
        _ tank: SpecialTank, state: inout AquariumState, available: Bool, on day: String,
        params: AquariumParams = .standard
    ) -> Bool {
        guard openProblem(tank, state: state, available: available, params: params) == nil else { return false }
        state.pearlsSpent += params.tankCost
        state.opened[tank.rawValue] = day
        return true
    }

    // MARK: - 造景

    /// 現在能不能買。能買是 nil。
    public static func buyProblem(_ decor: Decor, state: AquariumState) -> DecorBuyProblem? {
        if state.decor[decor.id] != nil { return .alreadyBought }
        if state.pearls < decor.cost { return .notEnoughPearls(short: decor.cost - state.pearls) }
        return nil
    }

    /// 用珍珠買，擺在 tank 那一缸（TankStatus.id，nil 是還沒選）。不能買就什麼都不動，回傳 false。
    @discardableResult
    public static func buy(
        _ decor: Decor, state: inout AquariumState, on day: String, tank: String? = nil
    ) -> Bool {
        guard buyProblem(decor, state: state) == nil else { return false }
        state.pearlsSpent += decor.cost
        state.decor[decor.id] = day
        state.decorTank[decor.id] = tank
        return true
    }

    /// 把買過的造景換到另一缸，不用珍珠。
    public static func place(_ decor: Decor, in tank: String, state: inout AquariumState) {
        guard state.owns(decor) else { return }
        state.decorTank[decor.id] = tank
    }

    /// 每個買過的造景現在擺在哪一缸（造景代號 → TankStatus.id）。tanks 照畫面上的順序給。
    /// 沒選過、或選的那一缸不在了，照順序平均分：第 i 個放第 i 除以缸數的餘數那一缸。
    public static func placements(_ state: AquariumState, tanks: [String]) -> [String: String] {
        guard !tanks.isEmpty else { return [:] }
        var result: [String: String] = [:]
        for (index, item) in Decor.all.filter({ state.owns($0) }).enumerated() {
            let picked = state.decorTank[item.id].flatMap { tanks.contains($0) ? $0 : nil }
            result[item.id] = picked ?? tanks[index % tanks.count]
        }
        return result
    }

    // MARK: - 調缸、深度

    /// 每調一次缸記一個日子（預算怎麼改看 Tanks.moved、Tanks.moveBudgets）。
    public static func recordMove(_ state: inout AquariumState, on day: String) {
        state.moves.append(day)
    }

    /// 這個月調過幾次缸。
    public static func moves(inMonthOf day: String, state: AquariumState) -> Int {
        let month = AquariumMonths.key(day)
        var count = 0
        for moved in state.moves where moved.hasPrefix(month) {
            count += 1
        }
        return count
    }

    /// 記下最深到過百分之幾（0 到 100），只增不減。有變深回傳 true。
    @discardableResult
    public static func updateDeepest(_ state: inout AquariumState, percent: Int) -> Bool {
        let clamped = min(100, max(0, percent))
        guard clamped > state.deepest else { return false }
        state.deepest = clamped
        return true
    }
}
