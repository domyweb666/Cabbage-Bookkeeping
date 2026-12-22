import Foundation

/// 畫面測試用：水族館玩了一個多月的樣子（配 DemoData 的四個月紀錄，啟動參數 -aquariumPlayed）。
/// 沒有這一份的話，月結、早上揭曉、買造景、儲蓄深海的深度都要等好幾天才輪得到，測試走不到。
/// - 水族館上個月 1 號開始，對過三次帳（上個月 10、17 號，這個月 2 號）。
/// - 儲蓄深海打開了，上個月 1 號開始存 60,000。
/// - 手上還有珍珠，買得起一個造景。上個月還沒月結。
/// - 孔雀魚、小丑魚住下來了，清潔蝦來過四次，再一次就住下來。昨天有飼料，一打開就有一晚可以揭曉。
public struct AquariumDemo: Sendable {
    public let goal: SavingsGoal
    public let reconciliations: [Reconciliation]
    public let state: AquariumState

    /// transactions 給示範資料的紀錄。今天要在 2 號以後，這個月那次對帳才不會在未來。
    public init(today: String, transactions: [Txn], days: Days) {
        let thisMonth = days.monthStart(of: today)
        let lastMonth = days.adding(months: -1, toMonthOf: today)
        let lastPrefix = String(lastMonth.prefix(8))
        let created = days.date(of: lastMonth) ?? Date(timeIntervalSince1970: 0)

        goal = SavingsGoal(
            ledgerId: nil, name: "旅行", target: 60000, startsOn: lastMonth,
            endsOn: days.adding(months: 4, toMonthOf: today), createdAt: created
        )

        var checks: [Reconciliation] = []
        for day in [lastPrefix + "10", lastPrefix + "17", String(thisMonth.prefix(8)) + "02"] {
            // 那一天為止記的都對得上：餘額就是一開始的 20,000 加上帳上的收入減支出。
            let until = transactions.filter { $0.occurredOn <= day }
            let net = Reconcile.bookNet(of: until, ledger: Ledger.mainID)
            checks.append(Reconciliation(
                ledgerId: nil, day: day, balance: 20000 + net, bookNet: net, difference: 0, adjustmentId: nil,
                createdAt: days.date(of: day) ?? created
            ))
        }
        reconciliations = checks

        var next = AquariumState()
        next.startedOn = lastMonth
        // 拿過舊玩法的飼料，水位說明才會出現。
        next.feedEarned = 40
        next.pearlsEarned = 130
        next.pearlsSpent = 45
        next.lastFedDay = days.adding(days: -1, to: today)
        next.visits = [
            "D01": FishVisit(times: 5, first: lastMonth, last: lastPrefix + "05"),
            "D02": FishVisit(times: 5, first: lastMonth, last: lastPrefix + "08"),
            "D05": FishVisit(times: 4, first: lastPrefix + "11", last: lastPrefix + "19"),
        ]
        next.settled = ["D01": lastPrefix + "05", "D02": lastPrefix + "08"]
        next.clues = ["D04": [.water]]
        next.opened = [SpecialTank.deep.rawValue: lastPrefix + "20"]
        next.decor = ["G01": lastPrefix + "20"]
        state = next
    }
}
