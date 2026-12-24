import Foundation

/// 畫面測試用：經營水族館玩到一半的樣子（啟動參數 -museumDemo）。
/// 照規則一天一天玩出來，所以紀錄、材料、門票、館彼此對得上。走法照 design/aquarium/museum-app/demo.js。
public enum MuseumDemo: String, CaseIterable, Sendable {
    /// 剛開始：一筆紀錄都沒有，只有開館送的。
    case start
    /// 第 33 天：開了珊瑚館，有門票可以收，招牌缸沒對上今天的客人。
    /// 手上的材料另外調過，蓋缸清單才看得到夠、要換、不夠三種。
    case mid
    /// 第 60 天：存夠了，收完門票就能開洄游館。上個月還沒月結。
    /// 八種造景都放了出來，大缸、裡面的大魚和造景是另外擺的，沒有從門票扣。
    case rich
    /// 剛從舊水族館更新上來：有紀錄、珍珠和來過的魚，館還沒換。
    case upgrade

    /// 沒指定今天時用這一天（週三，這一週還沒對帳）。
    public static let today = "2026-12-23"

    /// 今天是第幾天。
    private var length: Int {
        switch self {
        case .start: return 1
        case .mid, .upgrade: return 33
        case .rich: return 60
        }
    }

    /// 從第幾天起只存門票，留著開下一館。
    private var savesFrom: Int { self == .rich ? 34 : 999 }

    /// 示範要用的東西，一次算好。
    public struct Content: Sendable {
        public let transactions: [Txn]
        public let budgets: [Budget]
        public let reconciliations: [Reconciliation]
        public let state: AquariumState
    }

    // MARK: - 記了什麼

    private struct Bill {
        let category: String
        let note: String
        let amount: Int

        init(_ category: String, _ note: String, _ amount: Int) {
            self.category = category
            self.note = note
            self.amount = amount
        }
    }

    /// 七天輪一次的花費，編的。
    private static let week: [[Bill]] = [
        [Bill("飲食", "早餐", 65), Bill("交通", "捷運", 40), Bill("飲食", "晚餐", 260)],
        [Bill("飲食", "午餐", 120), Bill("日用", "衛生紙", 189)],
        [Bill("飲食", "便當", 110), Bill("娛樂", "電影", 330), Bill("飲食", "手搖飲", 60)],
        [Bill("飲食", "午餐", 120), Bill("交通", "公車", 30)],
        [Bill("交通", "油錢", 900), Bill("飲食", "午餐", 120), Bill("購物", "襪子", 199)],
        [Bill("飲食", "火鍋", 680), Bill("交通", "計程車", 210), Bill("訂閱", "影音月費", 270)],
        [Bill("飲食", "晚餐", 260), Bill("購物", "耳機", 1290)],
    ]

    /// 一週記五天，最後三天一定有記。
    private func isRecorded(_ number: Int) -> Bool {
        number > length - 4 || (number % 7 != 3 && number % 7 != 6)
    }

    private static func rows(number: Int, day: String, days: Days) -> [Txn] {
        let noon = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return week[number % 7].enumerated().map { order, bill in
            let category = Categories.named(bill.category)
            return Txn(
                fields: TxnFields(
                    type: category.kind, amount: bill.amount, occurredOn: day, categoryId: category.id, note: bill.note
                ),
                createdAt: noon.addingTimeInterval(Double(order) * 60), timeZone: days.timeZone.identifier
            )
        }
    }

    // MARK: - 玩到今天

    public func content(today: String, days: Days) -> Content {
        let first = days.adding(days: 1 - length, to: today)
        let lastMonth = AquariumMonths.key(days.adding(months: -1, toMonthOf: today))
        var museum = MuseumState(openedOn: first)
        var transactions: [Txn] = []
        var checks: [Reconciliation] = []

        for number in 1..<max(1, length) {
            let day = days.adding(days: number - 1, to: first)
            MuseumIncome.settle(&museum, today: day, days: days)
            MuseumIncome.collect(&museum)
            // 上個月過完了，1 號月結。rich 留著沒結，看得到月結的入口。
            if self == .mid, Days.number(of: day) == 1 {
                MuseumRules.creditMonthClose(&museum, month: lastMonth, on: day)
            }
            guard isRecorded(number) else { continue }
            let written = Self.rows(number: number, day: day, days: days)
            transactions += written
            MuseumRules.creditEntries(&museum, today: day, transactions: written, days: days)
            if days.weekday(of: day) == 3 {
                checks.append(Self.check(on: day, transactions: transactions, days: days))
                MuseumRules.creditReconcile(&museum, day: day, days: days)
            }
            Self.play(&museum, saves: number >= savesFrom, holds: number > length - 3)
            Self.pickStar(&museum, day: day, days: days)
        }
        MuseumIncome.settle(&museum, today: today, days: days)
        if self == .mid { Self.arrange(&museum) }
        if self == .rich { Self.decorate(&museum) }

        return Content(
            transactions: transactions,
            budgets: self == .start ? [] : [
                Budget(
                    month: days.monthStart(of: first), amount: 20000,
                    createdAt: days.date(of: first) ?? Date(timeIntervalSince1970: 0)
                ),
            ],
            reconciliations: checks,
            state: aquarium(museum, first: first, today: today, lastMonth: lastMonth, days: days)
        )
    }

    private func aquarium(
        _ museum: MuseumState, first: String, today: String, lastMonth: String, days: Days
    ) -> AquariumState {
        var state = AquariumState()
        // 剛開始的人什麼都還沒有，館等打開 app 時才開。
        guard self != .start else { return state }
        state.startedOn = first
        if self != .rich { state.closedMonths = [lastMonth: days.monthStart(of: today)] }
        guard self == .upgrade else {
            state.museum = museum
            return state
        }
        let yesterday = days.adding(days: -1, to: today)
        state.pearlsEarned = 35
        state.lastFedDay = yesterday
        state.lastPearlWeek = museum.lastReconcileWeek
        for id in ["D03", "D05", "D08", "D10", "V02", "F02", "D04"] {
            state.visits[id] = FishVisit(times: 1, first: yesterday, last: yesterday)
        }
        return state
    }

    private static func check(on day: String, transactions: [Txn], days: Days) -> Reconciliation {
        let net = Reconcile.bookNet(of: transactions, ledger: Ledger.mainID)
        let noon = days.date(of: day) ?? Date(timeIntervalSince1970: 0)
        return Reconciliation(
            ledgerId: nil, day: day, balance: 48260 + net, bookNet: net, difference: 0, adjustmentId: nil,
            createdAt: noon.addingTimeInterval(3600)
        )
    }

    // MARK: - 會排缸的人怎麼玩

    /// 先蓋缸，再補小魚，再開館，剩下的買中魚、大魚。saves：存著開下一館。holds：材料先留著。
    private static func play(_ state: inout MuseumState, saves: Bool, holds: Bool) {
        for _ in 0..<40 {
            if build(&state, saves: saves, holds: holds) { continue }
            if buy(upTo: .small, state: &state) { continue }
            let isFull = !state.sites.contains { $0 == nil }
            if isFull, !holds, !saves, MuseumRules.openHall(&state) { continue }
            if !saves, !(isFull && state.halls == 1), buy(upTo: .large, state: &state) { continue }
            return
        }
    }

    private static func build(_ state: inout MuseumState, saves: Bool, holds: Bool) -> Bool {
        guard !holds, let site = state.sites.firstIndex(where: { $0 == nil }) else { return false }
        if saves, site > 10 { return false }
        let size = MuseumParams.standard.sitesPerHall
        let beside: MuseumKind? = site % size == 0 ? nil : state.tank(at: site - 1)?.kind
        let mats = state.mats
        // 材料多的先蓋，一樣多照目錄順序。
        let kinds = MuseumKind.allCases.enumerated()
            .filter { $0.element != beside }
            .sorted { a, b in
                let left = mats[a.element], right = mats[b.element]
                return left == right ? a.offset < b.offset : left > right
            }
        for kind in kinds {
            if MuseumRules.build(kind.element, at: site, state: &state) { return true }
        }
        return false
    }

    private static func buy(upTo size: MuseumSize, state: inout MuseumState) -> Bool {
        for site in state.sites.indices {
            guard let tank = state.tank(at: site) else { continue }
            let room = MuseumRules.room(in: tank)
            let tickets = state.tickets
            // 只用草稿有的那 16 種。
            let fits = MuseumFish.all.prefix(16).filter { fish in
                fish.size.slots <= min(size.slots, room) && fish.home == tank.kind && !tank.fish.contains(fish.id)
                    && MuseumParams.standard.tickets(for: fish.size) <= tickets
            }
            guard let most = fits.map(\.size.slots).max(), let pick = fits.first(where: { $0.size.slots == most }) else {
                continue
            }
            if MuseumRules.addFish(pick.id, to: site, state: &state) { return true }
        }
        return false
    }

    /// 今天的客人想看的缸裡，挑人氣最高的當招牌。都沒有就不換。
    private static func pickStar(_ state: inout MuseumState, day: String, days: Days) {
        let guest = MuseumIncome.guest(on: day, state: state, days: days)
        let each = MuseumIncome.popularities(state)
        var best: Int?
        for site in state.sites.indices {
            guard let tank = state.tank(at: site), MuseumIncome.wants(guest, tank: tank) else { continue }
            if let kept = best, each[kept] >= each[site] { continue }
            best = site
        }
        if let best { MuseumRules.setStar(best, state: &state) }
    }

    /// 第 33 天的樣子：珊瑚館有一缸放了沉船，招牌擺在別缸；材料調成三種狀態都看得到。
    private static func arrange(_ state: inout MuseumState) {
        // 這艘不收門票：玩到這天剛好剩多少張會跟著規則變，差幾張就放不成沉船。
        state.freeShips = 1
        MuseumRules.addShip(to: 7, state: &state)
        MuseumRules.setStar(6, state: &state)
        state.mats = MuseumMats(food: 6, ride: 3, fun: 1, shop: 0)
        state.free = 0
    }

    /// 第 60 天的樣子：珊瑚館第二缸最大，放了沉船和兩個造景，也是招牌；另外幾缸各放一個。
    /// 每一館的第一缸留空，還放得下一個。
    private static func decorate(_ state: inout MuseumState) {
        let big = 7
        state.sites[big]?.level = 2
        state.sites[big]?.fish += ["D12", "V03"]
        MuseumRules.setStar(big, state: &state)
        let places = [
            (big, Decor.shipID), (big, "G08"), (big, "G04"), (8, "G01"), (9, "G05"), (10, "G03"),
            (1, "G02"), (3, "G06"), (5, "G04"),
        ]
        state.freeShips = 1
        for (site, id) in places {
            // 先當成收著的再放，手上的門票不變，才開得了下一館。
            if id != Decor.shipID { state.decorStock[id] = 1 }
            MuseumRules.addDecor(id, to: site, state: &state)
        }
    }
}
