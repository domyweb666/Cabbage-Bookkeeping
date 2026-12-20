@testable import FinanceCore
import XCTest

/// 一年模擬：用假資料照真的規則（AquariumRules、Reconcile、MonthClose、Visitors、Tanks、FixedPlan）一天一天跑 2026 一整年。
/// 三種人：一般（週一到週五記、每週日對帳、每月月結）、懶人（週二週六記、每月對帳一次、兩個月月結一次）、
/// 認真（每天記、每週日對帳、每月月結）。每一行用 AQUASIM| 開頭印出來，主會話從 CI log 抓表。
final class AquariumYearSimTests: XCTestCase {
    /// 一種人怎麼用。
    private struct Persona {
        var name: String
        /// 星期幾會記帳（Days.weekday：0 是週日）。
        var recordWeekdays: Set<Int>
        /// 記帳那天記幾筆。
        var entriesPerDay = 2
        /// 每筆金額乘幾倍。
        var amountScale = 1
        /// true 每週日對帳；false 一個月對一次（22 到 28 號之間的那個週六）。
        var weeklyReconcile = true
        /// 幾個月月結一次。
        var closeEvery = 1
        /// true 訂四類的預算；false 只訂一個總預算。
        var categoryBudgets = true
        /// 有沒有第二項固定支出（訂閱），五月會停掉。
        var subscription = true
        var savings = true
        var moves = true
        /// 這段時間完全沒打開 app，回來補一個大概的數字。
        var gap: DayRange?
        /// 這幾天（都要是會記帳的日子）順手補記昨天忘了的一筆。
        var catchUpDays: [String] = []
    }

    /// 2 月的三個週二，各補記一筆週一的。
    private static let februaryTuesdays = ["2026-02-10", "2026-02-17", "2026-02-24"]

    private static let normal = Persona(
        name: "一般", recordWeekdays: [1, 2, 3, 4, 5], gap: DayRange(from: "2026-04-03", to: "2026-04-12"),
        catchUpDays: februaryTuesdays
    )
    /// 懶人補記兩筆（3/7 週六、5/12 週二），加上 7 月空窗回來補的那筆大概，一共三筆。
    private static let lazy = Persona(
        name: "懶人", recordWeekdays: [2, 6], entriesPerDay: 1, weeklyReconcile: false, closeEvery: 2,
        categoryBudgets: false, subscription: false, savings: false, moves: false,
        gap: DayRange(from: "2026-07-01", to: "2026-07-21"), catchUpDays: ["2026-03-07", "2026-05-12"]
    )
    private static let diligent = Persona(
        name: "認真", recordWeekdays: [0, 1, 2, 3, 4, 5, 6], catchUpDays: februaryTuesdays
    )

    private struct Checkpoint {
        let label: String
        let feed: Int
        let pearls: Int
        let met: Int
        let hatched: Int
        let tanks: Int
        let decor: Int
        let guests: Int
    }

    /// 一個人的一年。
    private struct Sim {
        let persona: Persona
        let days = Days.taipei
        let params = AquariumParams.standard
        let book = CategoryBook()
        let main = Ledger.mainID
        let moveDays = ["2026-03-10", "2026-03-17", "2026-03-24"]

        var state = AquariumState()
        var transactions: [Txn] = []
        var budgets: [Budget] = []
        var fixed: [FixedExpense] = []
        var reconciliations: [Reconciliation] = []
        var goals: [SavingsGoal] = []

        /// 真實帳戶餘額。忘了記的支出只扣這裡，帳上沒有，要靠對帳找出來。
        var real = 30000
        /// 上次對帳之後，真實花了、帳上沒記的錢。
        var owed = 0
        var noon = Date(timeIntervalSince1970: 0)
        var minute = 0
        var done = Set<String>()
        var paidMonths = Set<String>()

        var checkpoints: [Checkpoint] = []
        var openDays = 0
        var maxFeedInDay = 0
        var feedGivenTwice = 0
        var pearlsByWeek: [String: Int] = [:]
        var lowestFeed = 0
        var lowestPearls = 0
        var wrongDifferences = 0
        var unmatchedAfterAdjust = 0

        init(_ persona: Persona) {
            self.persona = persona
        }

        // MARK: 一年

        mutating func run() {
            let marks = [
                "2026-01-07": "第 1 週", "2026-01-31": "第 1 個月", "2026-03-31": "第 3 個月",
                "2026-06-30": "第 6 個月", "2026-12-31": "第 12 個月",
            ]
            for index in 0..<365 {
                let day = days.adding(days: index, to: "2026-01-01")
                live(day, index: index)
                lowestFeed = min(lowestFeed, state.feedEarned - state.feedSpent)
                lowestPearls = min(lowestPearls, state.pearlsEarned - state.pearlsSpent)
                if let label = marks[day] {
                    checkpoints.append(checkpoint(label))
                }
            }
        }

        func checkpoint(_ label: String) -> Checkpoint {
            Checkpoint(
                label: label, feed: state.feedEarned, pearls: state.pearlsEarned, met: state.met.count,
                hatched: state.hatched.count, tanks: state.opened.count, decor: state.decor.count,
                guests: state.guestbook.count
            )
        }

        // MARK: 一天

        mutating func live(_ day: String, index: Int) {
            let weekday = days.weekday(of: day)
            let away = persona.gap?.contains(day) ?? false
            let records = !away && persona.recordWeekdays.contains(weekday)
            let reconciles = !away && isReconcileDay(day, weekday: weekday)
            // 第一天一定打開（水族館從這天開始）；其他日子有事要做才打開。
            guard index == 0 || records || reconciles else { return }
            openApp(day)
            chores(day)
            if records { record(day, index: index) }
            if reconciles { reconcile(day) }
            finish(day)
        }

        func isReconcileDay(_ day: String, weekday: Int) -> Bool {
            if persona.weeklyReconcile { return weekday == 0 }
            return weekday == 6 && (22...28).contains(Days.number(of: day))
        }

        func monthNumber(_ day: String) -> Int {
            Int(day.dropFirst(5).prefix(2)) ?? 0
        }

        mutating func stamp() -> Date {
            minute += 1
            return noon.addingTimeInterval(Double(minute) * 60)
        }

        /// 自己記一筆：帳上多一筆，真實餘額也跟著動。
        mutating func add(_ category: String, _ amount: Int, on day: String, estimate: DayRange? = nil) {
            let c = Categories.named(category)
            let at = stamp()
            let fields = TxnFields(type: c.kind, amount: amount, occurredOn: day, categoryId: c.id)
            transactions.append(Txn(fields: fields, createdAt: at, timeZone: "Asia/Taipei", estimate: estimate))
            if c.kind == .income {
                real += amount
            } else {
                real -= amount
            }
        }

        /// 打開 app：固定支出到期自動記、可以月結就月結、訪客結算和出題。
        mutating func openApp(_ day: String) {
            openDays += 1
            noon = days.date(of: day) ?? noon
            minute = 0
            AquariumRules.start(&state, on: day)

            let now = stamp()
            let due = FixedPlan.due(items: fixed, transactions: transactions, today: day, days: days, now: now)
            for row in due {
                transactions.append(row)
                real -= row.amount
            }

            if monthNumber(day) % persona.closeEvery == 0 {
                let pending = MonthClose.pending(today: day, state: state, transactions: transactions, days: days)
                if let month = pending {
                    MonthClose.close(month: month, state: &state, on: day, params: params)
                }
            }
            Visitors.settle(
                &state, today: day, transactions: transactions, reconciliations: reconciliations, book: book,
                days: days
            )
            Visitors.arrive(
                &state, today: day, ledger: main, transactions: transactions, reconciliations: reconciliations,
                book: book, days: days, params: params
            )
        }

        /// 排好的幾件事：第一天訂預算、第 2 週設固定支出、2 月開始存錢、3 月調缸 3 次、5 月停掉訂閱。
        mutating func chores(_ day: String) {
            if !done.contains("budgets") {
                done.insert("budgets")
                let month = days.monthStart(of: day)
                if persona.categoryBudgets {
                    let plan: [(name: String, amount: Int)] = [("飲食", 5000), ("交通", 3000), ("娛樂", 2000), ("日用", 2000)]
                    for item in plan {
                        let at = stamp()
                        let category = Categories.named(item.name).id
                        budgets.append(Budget(month: month, amount: item.amount, createdAt: at, categoryId: category))
                    }
                } else {
                    let at = stamp()
                    budgets.append(Budget(month: month, amount: 15000, createdAt: at))
                }
            }
            if day >= "2026-01-08", !done.contains("fixed") {
                done.insert("fixed")
                setFixed("居住", 12000, on: 5, startsOn: day)
                if persona.subscription { setFixed("訂閱", 390, on: 15, startsOn: day) }
            }
            if persona.savings, day >= "2026-02-01", !done.contains("goal") {
                done.insert("goal")
                let at = stamp()
                goals.append(SavingsGoal(
                    ledgerId: nil, name: "旅行", target: 265_000, startsOn: day, endsOn: "2026-12-31", createdAt: at
                ))
            }
            if persona.subscription, day >= "2026-05-11", !done.contains("ended") {
                done.insert("ended")
                let subscription = Categories.named("訂閱").id
                if let index = fixed.firstIndex(where: { $0.categoryId == subscription }) {
                    fixed[index] = fixed[index].ended(on: day)
                }
            }
            if persona.moves, state.moves.count < moveDays.count, day >= moveDays[state.moves.count] {
                move(day)
            }
        }

        mutating func setFixed(_ category: String, _ amount: Int, on number: Int, startsOn: String) {
            let at = stamp()
            let fields = FixedFields(
                amount: amount, categoryId: Categories.named(category).id, schedule: .monthly(day: number)
            )
            fixed.append(FixedExpense(fields: fields, startsOn: startsOn, createdAt: at))
        }

        /// 調缸：從娛樂那一缸移 500 到飲食。
        mutating func move(_ day: String) {
            let report = Analysis.report(
                month: day, today: day, transactions: transactions, budgets: budgets, book: book, days: days,
                fixed: fixed
            )
            let tanks = Tanks.daily(report: report, params: params)
            guard let from = tanks.first(where: { $0.category?.name == "娛樂" }),
                  let to = tanks.first(where: { $0.category?.name == "飲食" }) else { return }
            let at = stamp()
            let made = Tanks.moveBudgets(from: from, to: to, amount: 500, month: day, ledgerId: nil, now: at)
            guard !made.isEmpty else { return }
            budgets.append(contentsOf: made)
            AquariumRules.recordMove(&state, on: day)
        }

        /// 記帳的日子：5 號以後第一次記帳順便記薪水、空了一陣子回來補一個大概、補記昨天的、每天的幾筆。
        mutating func record(_ day: String, index: Int) {
            let month = String(day.prefix(7))
            if Days.number(of: day) >= 5, !paidMonths.contains(month) {
                paidMonths.insert(month)
                add("薪水", 42000, on: day)
            }
            if let gap = persona.gap, day > gap.to, !done.contains("gap") {
                done.insert("gap")
                // 沒打開的那幾天其實花了 1,500，回來只記得大概 1,400。
                add("其他", 1400, on: gap.to, estimate: gap)
                real -= 100
                owed += 100
            }
            // 隔天才想起來，補記昨天的一筆（記下那天比紀錄的日期晚）。
            if persona.catchUpDays.contains(day) {
                let yesterday = days.adding(days: -1, to: day)
                add("飲食", 80 * persona.amountScale, on: yesterday)
            }
            for entry in 0..<persona.entriesPerDay {
                let isMeal = entry % 2 == 0
                add(isMeal ? "飲食" : "交通", (isMeal ? 120 : 50) * persona.amountScale, on: day)
            }
            // 偶爾有一筆忘了記：錢花了，帳上沒有。
            if index % 20 == 10 {
                real -= 150
                owed += 150
            }
        }

        /// 對帳：輸入真實餘額，少了就補一筆「其他」，存一筆紀錄，這週第一次給珍珠。
        mutating func reconcile(_ day: String) {
            let latest = Reconcile.latest(in: reconciliations, ledger: main)
            var net = Reconcile.bookNet(of: transactions, ledger: main)
            let check = Reconcile.check(actual: real, latest: latest, bookNet: net)
            // 差額要剛好是這段時間忘了記的。
            if !check.isFirst {
                if check.missing != owed || check.extra != 0 { wrongDifferences += 1 }
            }
            owed = 0

            var adjustment: UUID?
            if let fields = Reconcile.adjustment(for: check, day: day, note: "對帳差額") {
                let at = stamp()
                let row = Txn(fields: fields, createdAt: at, timeZone: "Asia/Taipei")
                transactions.append(row)
                adjustment = row.id
                net = Reconcile.bookNet(of: transactions, ledger: main)
            }
            let at = stamp()
            let entry = Reconciliation(
                ledgerId: nil, day: day, balance: real, bookNet: net, difference: check.difference,
                adjustmentId: adjustment, createdAt: at
            )
            reconciliations.append(entry)
            // 補完之後馬上再對一次要對得上。
            if !Reconcile.check(actual: real, latest: entry, bookNet: net).isMatched { unmatchedAfterAdjust += 1 }

            let pearls = AquariumRules.creditReconcile(&state, day: day, days: days, params: params)
            let week = Reconcile.weekStart(of: day, days: days)
            pearlsByWeek[week, default: 0] += pearls
        }

        /// 一天的最後：拿飼料、看新遇到的魚、便宜的先孵、珍珠先開缸再買便宜的造景。
        mutating func finish(_ day: String) {
            let gained = AquariumRules.feed(&state, today: day, transactions: transactions, days: days, params: params)
            maxFeedInDay = max(maxFeedInDay, gained)
            let again = AquariumRules.feed(&state, today: day, transactions: transactions, days: days, params: params)
            feedGivenTwice += again

            let snapshot = AquariumSnapshot(
                transactions: transactions, budgets: budgets, fixed: fixed, reconciliations: reconciliations,
                goals: goals, state: state, book: book, today: day, days: days, params: params
            )
            AquariumRules.refresh(&state, snapshot: snapshot, on: day)

            let before = state
            let waiting = Fish.all.filter { before.met[$0.id] != nil && before.hatched[$0.id] == nil }
                .sorted { (a: Fish, b: Fish) -> Bool in
                    a.cost == b.cost ? a.id < b.id : a.cost < b.cost
                }
            for fish in waiting {
                AquariumRules.hatch(fish, state: &state, on: day)
            }
            spendPearls(day)
        }

        mutating func spendPearls(_ day: String) {
            // 能開的缸先開；珍珠還不夠就先存著，不買造景。
            var saving = false
            for tank in SpecialTank.allCases {
                if state.opened[tank.rawValue] != nil { continue }
                if !Tanks.isAvailable(tank, fixed: fixed, goals: goals) { continue }
                let opened = AquariumRules.open(tank, state: &state, available: true, on: day, params: params)
                if !opened { saving = true }
            }
            if saving { return }
            let shop = Decor.all.sorted { (a: Decor, b: Decor) -> Bool in
                a.cost == b.cost ? a.id < b.id : a.cost < b.cost
            }
            for item in shop {
                if state.decor[item.id] != nil { continue }
                let bought = AquariumRules.buy(item, state: &state, on: day)
                if !bought { break }
            }
        }
    }

    // MARK: - 跑與驗

    private func simulate(_ persona: Persona) -> Sim {
        var sim = Sim(persona)
        sim.run()
        return sim
    }

    private func printTable(_ sim: Sim) {
        let name = sim.persona.name
        for row in sim.checkpoints {
            let numbers = [row.feed, row.pearls, row.met, row.hatched, row.tanks, row.decor, row.guests]
            let text = numbers.map { String($0) }.joined(separator: "|")
            print("AQUASIM|\(name)|\(row.label)|\(text)")
        }
        let met = Fish.all.filter { sim.state.met[$0.id] != nil }.map(\.id).joined(separator: ",")
        let unhatched = Fish.all.filter { sim.state.hatched[$0.id] == nil }.map(\.id).joined(separator: ",")
        print("AQUASIM|\(name)|年底遇到的|\(met)")
        print("AQUASIM|\(name)|年底沒孵的|\(unhatched)")
        print("AQUASIM|\(name)|年底手上|飼料 \(sim.state.feed)|珍珠 \(sim.state.pearls)|打開 \(sim.openDays) 天")
    }

    /// 每一種人都要守的：飼料一天最多 3、對帳珍珠一週最多 5、餘額不會變負、對帳的差額算得對。
    private func checkRules(_ sim: Sim) {
        let name = sim.persona.name
        XCTAssertEqual(sim.checkpoints.count, 5, name)
        XCTAssertLessThanOrEqual(sim.maxFeedInDay, 3, "\(name)：飼料一天最多 3")
        XCTAssertEqual(sim.feedGivenTwice, 0, "\(name)：同一天不會給第二次")
        XCTAssertLessThanOrEqual(sim.state.feedEarned, sim.openDays * 3, name)
        for (week, pearls) in sim.pearlsByWeek {
            XCTAssertLessThanOrEqual(pearls, 5, "\(name)：\(week) 那一週對帳珍珠超過 5")
        }
        let fromReconcile = sim.pearlsByWeek.values.reduce(0, +)
        let fromClose = sim.state.closedMonths.count * 10
        XCTAssertEqual(sim.state.pearlsEarned, fromReconcile + fromClose, "\(name)：珍珠只從對帳和月結來")
        XCTAssertGreaterThanOrEqual(sim.lowestFeed, 0, "\(name)：飼料不會變負")
        XCTAssertGreaterThanOrEqual(sim.lowestPearls, 0, "\(name)：珍珠不會變負")
        XCTAssertEqual(sim.state.feed, sim.state.feedEarned - sim.state.feedSpent, name)
        XCTAssertEqual(sim.state.pearls, sim.state.pearlsEarned - sim.state.pearlsSpent, name)
        XCTAssertEqual(sim.wrongDifferences, 0, "\(name)：對帳差額要等於忘了記的")
        XCTAssertEqual(sim.unmatchedAfterAdjust, 0, "\(name)：補完差額要對得上")
    }

    func testAYearOfThreePeople() {
        print("AQUASIM|誰|什麼時候|累計飼料|累計珍珠|遇到幾種|孵了幾種|開了幾個缸|買了幾個造景|留下的訪客")
        let normal = simulate(AquariumYearSimTests.normal)
        let lazy = simulate(AquariumYearSimTests.lazy)
        let diligent = simulate(AquariumYearSimTests.diligent)
        for sim in [normal, lazy, diligent] {
            printTable(sim)
            checkRules(sim)
        }

        // 一般使用者：第 1 週跟產品文件的示意表一樣（15 份飼料、5 顆珍珠）。
        XCTAssertEqual(normal.checkpoints.first?.feed, 15)
        XCTAssertEqual(normal.checkpoints.first?.pearls, 5)
        // 第 12 個月 18 種都遇到，也都孵得起。
        let notMet = Fish.all.filter { normal.state.met[$0.id] == nil }.map(\.id)
        XCTAssertEqual(notMet, [], "一般使用者年底要 18 種都遇到")
        let notHatched = Fish.all.filter { normal.state.hatched[$0.id] == nil }.map(\.id)
        XCTAssertEqual(notHatched, [], "一般使用者年底要 18 種都孵出來")
        XCTAssertGreaterThanOrEqual(normal.state.feedEarned, Fish.totalCost)
        // 認真的人也是 18 種都遇到（飛魚看補記，不用中斷過才遇得到）。
        let diligentNotMet = Fish.all.filter { diligent.state.met[$0.id] == nil }.map(\.id)
        XCTAssertEqual(diligentNotMet, [], "認真的人年底要 18 種都遇到")

        // 懶人第 12 個月至少孵 8 種。
        XCTAssertGreaterThanOrEqual(lazy.state.hatched.count, 8, "懶人年底至少孵 8 種")
    }

    /// 花越多錢、記越多筆，拿到的飼料和珍珠一樣多。
    func testSpendingOrRecordingMoreEarnsNothingExtra() {
        let base = simulate(AquariumYearSimTests.normal)
        var spender = AquariumYearSimTests.normal
        spender.name = "一般（每筆花十倍）"
        spender.amountScale = 10
        var writer = AquariumYearSimTests.normal
        writer.name = "一般（每天記三倍筆數）"
        writer.entriesPerDay = 6
        for persona in [spender, writer] {
            let sim = simulate(persona)
            printTable(sim)
            checkRules(sim)
            XCTAssertEqual(sim.state.feedEarned, base.state.feedEarned, "\(persona.name)：飼料一樣多")
            XCTAssertEqual(sim.state.pearlsEarned, base.state.pearlsEarned, "\(persona.name)：珍珠一樣多")
        }
    }
}
