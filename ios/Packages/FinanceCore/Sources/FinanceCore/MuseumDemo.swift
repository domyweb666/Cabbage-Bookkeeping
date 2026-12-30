import Foundation

/// 畫面測試用：經營水族館玩到一半的樣子（啟動參數 -museumDemo）。
/// 照規則一天一天玩出來（記帳、裝開館布置、修缸、買魚），紀錄和每天的門票對得上。
/// 畫面測試要看得到的樣子（開了珊瑚館、能開洄游館）不靠運氣：玩到那天還沒有的，最後直接補上（ensure）。
public enum MuseumDemo: String, CaseIterable, Sendable {
    /// 剛開始：一筆紀錄都沒有，只有開館送的。
    case start
    /// 第 33 天：開館布置裝了 4 樣、3 星，開了珊瑚館，有門票可以收，招牌缸沒對上今天的客人。
    /// 手上的材料另外調過，修缸清單才看得到夠、不夠兩種。
    case mid
    /// 第 60 天：開館布置裝完、4 星，收完門票就能開洄游館。上個月還沒月結。
    /// 八種造景都放了出來，大缸、裡面的大魚和造景是另外擺的，沒有從門票扣。
    case rich
    /// 剛從舊水族館更新上來：有紀錄、珍珠和來過的魚，館還沒換。
    case upgrade
    /// 接手水族館之前就在玩的人：館跟 mid 一樣，但存檔是舊的，開館布置一樣都還沒裝。
    /// 打開 app 會補上接手日，看到的是舊玩家的說明，不是開場的卡。
    case veteran
    /// 空地的畫面測試用：館跟 mid 一樣，另外淺海館蓋了紀念品店（1 級，店裡 2 份貨），珊瑚館的空地還沒蓋、蓋得起。
    /// 手上有貝殼和自選材料，補得了貨，也升得起。
    case lots
    /// 空地的畫面測試用：館跟 mid 一樣，淺海館是休息區（2 級），珊瑚館是小吃部（1 級）沒貨，手上沒有海藻也沒有自選材料。
    case lotsOut
    /// 員工的畫面測試用：館跟 mid 一樣，兩塊空地都蓋了（淺海館紀念品店 2 級有貨、珊瑚館休息區），售票亭和過濾機房各 1 級，
    /// 一位都還沒請，門票夠請人、培訓、請走再請回來。館上面那一條會是「可以請採購員了」。
    case staff
    /// 員工的畫面測試用：售票員 2 級、飼育員 1 級、採購員 1 級在職，導覽員 2 級已經請走。
    /// 淺海館的紀念品店沒貨、手上有貝殼，珊瑚館的小吃部有貨。昨天記過帳、還沒換日：
    /// 打開 app 才換日，看得到售票員代收、採購員補貨那一句。
    case staffOn
    /// 後面四樣設施的畫面測試用：館照 mid 玩出來，再直接開到第 5 館。飼料間 1 級、導覽板 2 級、繁殖室 2 級、表演池 1 級，
    /// 繁殖室有 3 隻小魚在等（滿了），這一週還沒辦過特展，今天開館就是特展日。門票和材料夠再升飼料間。
    case late
    /// 跟 late 一樣，但這一週的特展辦過了，繁殖室 1 級、沒有小魚在等，再開館 4 天才生。
    case lateQuiet
    /// 只開了淺海館、修好 3 個缸：有開銷、有那一條，可是還不能請人，看得到員工那一區的那一句。
    case oneHall

    /// 沒指定今天時用這一天（週三，這一週還沒對帳）。
    public static let today = "2026-12-23"

    /// 今天是第幾天。
    private var length: Int {
        switch self {
        case .start: return 1
        case .mid, .upgrade, .veteran, .lots, .lotsOut, .staff, .staffOn, .late, .lateQuiet: return 33
        case .oneHall: return 8
        case .rich: return 60
        }
    }

    /// 館照 mid 的樣子玩出來、擺出來的幾種。
    private var isMid: Bool {
        switch self {
        case .mid, .veteran, .lots, .lotsOut, .staff, .staffOn, .late, .lateQuiet: return true
        case .start, .rich, .upgrade, .oneHall: return false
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

    /// 示範的那幾週照沒有開銷的時候算：畫面測試認的是這幾份存檔原本的門票數，加了飼料和水電也不要變。
    /// 要看結算單的示範另外做一份。
    private static let history: MuseumParams = {
        var params = MuseumParams.standard
        params.costFromTanks = .max
        return params
    }()

    public func content(today: String, days: Days) -> Content {
        let first = days.adding(days: 1 - length, to: today)
        let lastMonth = AquariumMonths.key(days.adding(months: -1, toMonthOf: today))
        var museum = MuseumState(openedOn: first)
        var transactions: [Txn] = []
        var checks: [Reconciliation] = []

        for number in 1..<max(1, length) {
            let day = days.adding(days: number - 1, to: first)
            MuseumIncome.settle(&museum, today: day, days: days, params: Self.history)
            MuseumIncome.collect(&museum)
            // 上個月過完了，1 號月結。rich 留著沒結，看得到月結的入口。
            if isMid, Days.number(of: day) == 1 {
                MuseumRules.creditMonthClose(&museum, month: lastMonth, on: day)
            }
            guard isRecorded(number) else { continue }
            let written = Self.rows(number: number, day: day, days: days)
            transactions += written
            MuseumRules.creditEntries(&museum, today: day, transactions: written, days: days, params: Self.history)
            if days.weekday(of: day) == 3 {
                checks.append(Self.check(on: day, transactions: transactions, days: days))
                MuseumRules.creditReconcile(&museum, day: day, days: days)
            }
            // oneHall 不自己修缸、不開館，最後直接擺三缸，才一定停在一間館。
            Self.play(
                &museum, number: number, saves: number >= savesFrom,
                holds: self == .oneHall || number > length - 3
            )
            Self.pickStar(&museum, day: day, days: days)
        }
        // staffOn 留著昨天不換日，打開 app 才換，售票員和採購員那時候才上工。
        if self != .staffOn { MuseumIncome.settle(&museum, today: today, days: days, params: Self.history) }
        if isMid {
            Self.ensure(&museum, tanks: 8, paid: 4)
            Self.arrange(&museum)
        }
        if self == .lots { Self.stock(&museum) }
        if self == .lotsOut { Self.sellOut(&museum) }
        if self == .staff { Self.staffReady(&museum) }
        if self == .staffOn { Self.staffWorking(&museum) }
        if self == .late || self == .lateQuiet { Self.lateFacilities(&museum, isQuiet: self == .lateQuiet) }
        if self == .oneHall { Self.firstHallOnly(&museum) }
        if self == .veteran {
            museum.takeoverOn = nil
            museum.paid = 0
            museum.schemaVersion = 1
        }
        if self == .rich {
            Self.ensure(&museum, tanks: 11, paid: 6)
            Self.decorate(&museum)
        }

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

    /// 先裝開館布置，再修缸，再補小魚，再開館，剩下的買中魚、大魚。saves：存著開下一館。holds：材料先留著。
    private static func play(_ state: inout MuseumState, number: Int, saves: Bool, holds: Bool) {
        for _ in 0..<40 {
            // 一週最多裝一樣，示範資料的星等和門票才跟以前一樣。
            if state.paid <= (number - 1) / 7, MuseumTakeover.installPiece(&state) { continue }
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
        let mats = state.mats
        // 材料多的先修，一樣多照目錄順序。
        let kinds = MuseumKind.allCases.enumerated()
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

    /// 前 tanks 個缸位都要有缸、有魚，開館布置至少裝了 paid 樣，珊瑚館要開著。照規則玩出來已經有的不動。
    private static func ensure(_ state: inout MuseumState, tanks: Int, paid: Int) {
        let size = MuseumParams.standard.sitesPerHall
        if state.halls < 2 {
            state.halls = 2
            state.sites += Array(repeating: nil, count: size)
        }
        let small: [MuseumKind: [String]] = [
            .food: ["D01", "D02"], .ride: ["D10", "D05"], .fun: ["V02", "D03"], .shop: ["F03", "F02"],
        ]
        for site in 0..<min(tanks, state.sites.count) {
            if state.sites[site] == nil {
                state.sites[site] = MuseumTank(kind: MuseumKind.allCases[site % 4], hall: site / size)
            }
            guard let tank = state.sites[site], tank.fish.isEmpty else { continue }
            state.sites[site]?.fish = small[tank.kind] ?? []
        }
        state.paid = max(state.paid, paid)
    }

    /// 第 33 天的樣子：珊瑚館有一缸放了沉船，招牌擺在別缸；材料調成夠和不夠都看得到。
    private static func arrange(_ state: inout MuseumState) {
        // 這艘不收門票：玩到這天剛好剩多少張會跟著規則變，差幾張就放不成沉船。
        state.freeShips = 1
        MuseumRules.addShip(to: 7, state: &state)
        MuseumRules.setStar(6, state: &state)
        state.mats = MuseumMats(food: 6, ride: 3, fun: 1, shop: 0)
        state.free = 0
        // 裝了四樣以後手上常常剩 0 張。留 60 張：看得到「可以修了」，修一缸（珊瑚館 50 張）之後又不夠。
        state.tickets = max(state.tickets, 60)
    }

    /// 空地的示範：淺海館蓋了紀念品店、店裡 2 份貨，珊瑚館的空地留著。直接擺上去，沒有從門票和材料扣。
    /// 門票和材料補到珊瑚館的空地蓋得起（4 份、200 張）、紀念品店也升得起，貝殼和自選材料都有，補貨兩種都看得到。
    private static func stock(_ state: inout MuseumState) {
        guard state.lots.indices.contains(1) else { return }
        state.lots[0] = MuseumLot(kind: .gift, level: 1, stock: 2)
        state.lots[1] = nil
        state.mats = MuseumMats(food: 6, ride: 3, fun: 1, shop: 5)
        state.free = 2
        state.tickets = max(state.tickets, 600)
    }

    /// 空地的示範：淺海館是休息區 2 級，珊瑚館是小吃部沒貨。手上沒有海藻、沒有自選材料，看得到「記吃喝的帳會拿到」。
    private static func sellOut(_ state: inout MuseumState) {
        guard state.lots.indices.contains(1) else { return }
        state.lots[0] = MuseumLot(kind: .lounge, level: 2)
        state.lots[1] = MuseumLot(kind: .snack, level: 1)
        state.mats = MuseumMats(food: 0, ride: 3, fun: 1, shop: 0)
        state.free = 0
    }

    /// 員工的示範：一位都還沒請。空地都蓋了、設施各升一級，下一樣最便宜的就是請採購員（100 張）。
    /// 直接擺上去，沒有從門票和材料扣。門票補到請人、培訓、請走再請回來都夠。
    private static func staffReady(_ state: inout MuseumState) {
        guard state.lots.indices.contains(1) else { return }
        state.lots[0] = MuseumLot(kind: .gift, level: 2, stock: 2)
        state.lots[1] = MuseumLot(kind: .lounge, level: 1)
        state.boothLevel = 1
        state.filterLevel = 1
        state.mats = MuseumMats(food: 6, ride: 3, fun: 1, shop: 5)
        state.free = 0
        state.tickets = max(state.tickets, 800)
    }

    /// 員工的示範：三位在職、一位請走。紀念品店沒貨、手上有貝殼，採購員換日時會補一份。
    private static func staffWorking(_ state: inout MuseumState) {
        guard state.lots.indices.contains(1) else { return }
        state.lots[0] = MuseumLot(kind: .gift, level: 1, stock: 0)
        state.lots[1] = MuseumLot(kind: .snack, level: 1, stock: 4)
        state.boothLevel = 1
        state.staff[.clerk] = MuseumStaff(level: 2, isHired: true)
        state.staff[.keeper] = MuseumStaff(level: 1, isHired: true)
        state.staff[.guide] = MuseumStaff(level: 2, isHired: false)
        state.staff[.buyer] = MuseumStaff(level: 1, isHired: true)
        state.mats = MuseumMats(food: 2, ride: 3, fun: 1, shop: 5)
        state.free = 0
        state.tickets = max(state.tickets, 800)
    }

    /// 後面四樣設施的示範：直接開到第 5 館，後面三館各擺兩缸，四樣設施各有等級。沒有從門票和材料扣。
    /// 招牌換成有沉船的那一缸（今天的客人想看），再請一位導覽員，導覽板才有東西可以多賣。
    /// isQuiet：這一週的特展辦過了（照玩出來的紀錄），繁殖室沒有小魚在等。不然把紀錄清掉，今天開館就是特展日。
    private static func lateFacilities(_ state: inout MuseumState, isQuiet: Bool) {
        let size = MuseumParams.standard.sitesPerHall
        let small: [MuseumKind: [String]] = [
            .food: ["D01", "D02"], .ride: ["D10", "D05"], .fun: ["V02", "D03"], .shop: ["F03", "F02"],
        ]
        state.halls = 5
        state.sites += Array(repeating: nil, count: max(0, 5 * size - state.sites.count))
        for hall in 2..<5 {
            for order in 0..<2 {
                let kind = MuseumKind.allCases[(hall + order) % 4]
                state.sites[hall * size + order] = MuseumTank(kind: kind, hall: hall, fish: small[kind] ?? [])
            }
        }
        MuseumRules.setStar(7, state: &state)
        state.lots[0] = MuseumLot(kind: .gift, level: 2, stock: 3)
        state.lots[1] = MuseumLot(kind: .lounge, level: 1)
        state.boothLevel = 2
        state.filterLevel = 1
        state.pantryLevel = 1
        state.boardLevel = 2
        state.nurseryLevel = isQuiet ? 1 : 2
        state.poolLevel = 1
        state.staff[.guide] = MuseumStaff(level: 1, isHired: true)
        state.babies = isQuiet ? [] : ["D01", "D10", "V02"]
        state.bornCount = isQuiet ? 0 : 3
        state.breedDays = isQuiet ? 1 : MuseumParams.standard.nurseryDays(level: 2)
        if !isQuiet { state.showWeek = nil }
        state.mats = MuseumMats(food: 6, ride: 6, fun: 6, shop: 6)
        state.free = 4
        state.tickets = max(state.tickets, 6000)
    }

    /// 只有淺海館的示範：前三個缸位都有缸、有魚，開始有開銷；還沒開第二間館，不能請人。
    private static func firstHallOnly(_ state: inout MuseumState) {
        let small: [MuseumKind: [String]] = [.food: ["D01", "D02"], .ride: ["D10", "D05"], .fun: ["V02", "D03"]]
        for site in 0..<min(3, state.sites.count) {
            if state.sites[site] == nil {
                state.sites[site] = MuseumTank(kind: MuseumKind.allCases[site % 3], hall: 0)
            }
            guard let tank = state.sites[site], tank.fish.isEmpty else { continue }
            state.sites[site]?.fish = small[tank.kind] ?? ["D01"]
        }
        state.tickets = max(state.tickets, 60)
    }

    /// 第 60 天的樣子：珊瑚館第二缸最大，放了沉船和兩個造景，也是招牌；另外幾缸各放一個。
    /// 每一館的第一缸留空，還放得下一個。其他的缸加大一次、各放大中小三條，人氣才到 4 星；
    /// 門票和自選材料也補到開得了洄游館、第一缸變得大。
    private static func decorate(_ state: inout MuseumState) {
        let big = 7
        let trio: [MuseumKind: [String]] = [
            .food: ["D04", "V01", "D01"], .ride: ["V03", "D12", "D10"], .fun: ["D11", "D06", "V02"],
            .shop: ["D07", "D08", "F03"],
        ]
        for site in state.sites.indices where ![0, 6, big].contains(site) {
            guard let tank = state.sites[site], tank.level == 0 else { continue }
            state.sites[site]?.level = 1
            state.sites[site]?.fish = trio[tank.kind] ?? tank.fish
        }
        state.tickets = max(state.tickets, 1300)
        state.free = max(state.free, 10)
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
