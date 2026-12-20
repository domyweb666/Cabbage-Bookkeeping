import Foundation

// 水族館的規則：飼料、珍珠、遇到、孵化、開缸、造景、調缸、深度。都是純函式，改的只有傳進來的那份 state。
// 月結在 AquariumMonth.swift，訪客在 AquariumVisitors.swift。

/// 為什麼現在不能孵。
public enum HatchProblem: Hashable, Sendable {
    /// 已經孵了。
    case alreadyHatched
    /// 還沒遇到。
    case notMet
    /// 牠住的缸還沒打開。
    case tankClosed(SpecialTank)
    /// 飼料不夠，還差多少。
    case notEnoughFeed(short: Int)
}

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

    /// 飼料：已經開始、今天還沒拿過、今天有自己記的還在的紀錄，就給 params.feedPerDay。回傳拿到幾份。
    /// 「自己記的」不含固定支出自動記的；看的是「今天打開來記」，不是紀錄填的日期。
    /// 按天算不按筆：記一筆和記十筆、花十元和花一萬，拿到的一樣多。
    @discardableResult
    public static func feed(
        _ state: inout AquariumState, today: String, transactions: [Txn], days: Days,
        params: AquariumParams = .standard
    ) -> Int {
        guard state.hasStarted else { return 0 }
        if let last = state.lastFedDay, last >= today { return 0 }
        guard let noon = days.date(of: today) else { return 0 }
        // 先用時間差篩掉不可能是今天的（離今天中午超過 36 小時），剩下的才問是哪一天。
        let wroteToday = transactions.contains { row in
            guard row.deletedAt == nil, row.fixed == nil else { return false }
            guard abs(row.createdAt.timeIntervalSince(noon)) < 129_600 else { return false }
            return days.day(of: row.createdAt) == today
        }
        guard wroteToday else { return 0 }
        state.lastFedDay = today
        state.feedEarned += params.feedPerDay
        return params.feedPerDay
    }

    // MARK: - 遇到

    /// 條件做到了沒（只看數字，不管以前遇到過沒）。
    public static func isMet(_ fish: Fish, in snapshot: AquariumSnapshot) -> Bool {
        snapshot.value(fish.metric) >= fish.goal
    }

    /// 進度，夾在 0 到門檻之間。畫面上寫「4／7」用這個。
    public static func progress(of fish: Fish, in snapshot: AquariumSnapshot) -> Int {
        min(fish.goal, max(0, snapshot.value(fish.metric)))
    }

    /// 這次新遇到的：還沒遇到過、數字到了門檻。
    public static func newlyMet(_ snapshot: AquariumSnapshot, state: AquariumState) -> [Fish] {
        Fish.all.filter { state.met[$0.id] == nil && isMet($0, in: snapshot) }
    }

    /// 把新遇到的記上日期，回傳這次新遇到的。遇到的不收回：之後刪了紀錄、數字掉回門檻以下也留著。
    /// 水族館還沒開始就不記（第一次打開那天再一起記）。
    @discardableResult
    public static func markMet(_ snapshot: AquariumSnapshot, state: inout AquariumState, on day: String) -> [Fish] {
        guard state.hasStarted else { return [] }
        let newly = newlyMet(snapshot, state: state)
        for fish in newly {
            state.met[fish.id] = day
        }
        return newly
    }

    /// 資料有變的時候叫一次：更新最深的深度，再把新遇到的記上日期。回傳這次新遇到的。
    @discardableResult
    public static func refresh(_ state: inout AquariumState, snapshot: AquariumSnapshot, on day: String) -> [Fish] {
        guard state.hasStarted else { return [] }
        updateDeepest(&state, percent: snapshot.deepest)
        return markMet(snapshot, state: &state, on: day)
    }

    // MARK: - 孵化

    /// 現在能不能孵。能孵是 nil。
    public static func hatchProblem(_ fish: Fish, state: AquariumState) -> HatchProblem? {
        if state.hatched[fish.id] != nil { return .alreadyHatched }
        if state.met[fish.id] == nil { return .notMet }
        if let tank = fish.special, state.opened[tank.rawValue] == nil { return .tankClosed(tank) }
        if state.feed < fish.cost { return .notEnoughFeed(short: fish.cost - state.feed) }
        return nil
    }

    /// 用飼料孵出來。不能孵就什麼都不動，回傳 false。
    @discardableResult
    public static func hatch(_ fish: Fish, state: inout AquariumState, on day: String) -> Bool {
        guard hatchProblem(fish, state: state) == nil else { return false }
        state.feedSpent += fish.cost
        state.hatched[fish.id] = day
        return true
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

    /// 用珍珠買。不能買就什麼都不動，回傳 false。
    @discardableResult
    public static func buy(_ decor: Decor, state: inout AquariumState, on day: String) -> Bool {
        guard buyProblem(decor, state: state) == nil else { return false }
        state.pearlsSpent += decor.cost
        state.decor[decor.id] = day
        return true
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
