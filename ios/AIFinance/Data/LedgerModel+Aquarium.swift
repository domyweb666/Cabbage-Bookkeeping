import FinanceCore
import Foundation

// 白菜水族館第二段（多米 2026-12-20）：日常缸、打開固定缸和儲蓄深海、調缸。晚上放飼料在 LedgerModel+AquariumNight.swift。
// 規則都在 FinanceCore 的 Aquarium 開頭那幾個檔，這裡只負責把資料交進去、把結果存起來。
// 進度的存檔走 updateAquarium（LedgerModel+Reconcile.swift），什麼時候算由 AquariumCenter 決定。

extension LedgerModel {
    /// 目前這本帳這個月的日常缸，最多四缸。
    var dailyTanks: [TankStatus] {
        // 報表有存起來的那份，拿現成的時候不會讀到紀錄和預算；先碰一下，資料變了畫面才會跟著重畫。
        _ = transactions
        _ = budgets
        _ = book
        return Tanks.daily(report: report(month: today))
    }

    /// 「這個月」那一缸裡的記帳小魚各是哪一類：這個月每一類記了幾筆就幾條，各類輪流排，最多 limit 條。
    func monthSchool(limit: Int) -> [TxCategory] {
        _ = transactions
        _ = book
        let lines: [CategoryLine] = report(month: today).categories
        var left: [Int] = lines.map { $0.count }
        var school: [TxCategory] = []
        var added = true
        while added, school.count < limit {
            added = false
            for index in lines.indices where left[index] > 0 && school.count < limit {
                school.append(lines[index].category)
                left[index] -= 1
                added = true
            }
        }
        return school
    }

    /// 缸內頁每條記帳小魚對到的那一筆帳：這一缸這個月的支出，新的在前（同一天照明細的順序），最多 fishCount 筆。
    /// 一類一缸的只拿那個分類的；「這個月」那一缸拿這個月全部的支出。
    /// 「這個月」跟報表同一個算法：日期落在同一個月（Days.monthStart）、沒刪掉的支出。
    func tankEntries(of status: TankStatus) -> [Txn] {
        _ = book
        let month: String = days.monthStart(of: today)
        let rows: [Txn] = transactions.filter { (row: Txn) -> Bool in
            guard row.deletedAt == nil, row.type == .expense, days.monthStart(of: row.occurredOn) == month else {
                return false
            }
            guard let category = status.category else { return true }
            return book.category(of: row).id == category.id
        }
        let newest: [Txn] = rows.sorted { (a: Txn, b: Txn) -> Bool in
            if a.occurredOn != b.occurredOn { return a.occurredOn > b.occurredOn }
            return a.rank > b.rank
        }
        return Array(newest.prefix(max(0, status.fishCount)))
    }

    /// 一條記帳小魚給讀螢幕念的：魚名、分類、金額、日期；稀有色的最前面多一句。
    func fishSpoken(_ row: Txn) -> String {
        Words.Aquarium.fishSpoken(
            category: book.category(of: row), amount: row.amount, day: title(for: row.occurredOn),
            isRare: SmallFishRules.isRare(row)
        )
    }

    /// 全部帳本裡還在用的固定支出，設得早的在前。固定缸全 app 一個，不分帳本。
    var aquariumFixed: [FixedExpense] {
        allFixed.filter { $0.endedOn == nil }.sorted { $0.createdAt < $1.createdAt }
    }

    /// 固定缸、儲蓄深海現在有沒有東西可以放（有固定支出、有在存錢）。
    func isTankAvailable(_ tank: SpecialTank) -> Bool {
        Tanks.isAvailable(tank, fixed: allFixed, goals: allGoals)
    }

    /// 儲蓄深海現在多深。要掃全部紀錄，不要在畫面重畫時叫。
    func countAquarium() -> AquariumSnapshot {
        AquariumSnapshot(
            transactions: allTransactions, reconciliations: allReconciliations, goals: allGoals, state: aquarium
        )
    }

    /// 第一次進水族館頁：從今天算開始。已經開始過就什麼都不動。
    func startAquarium() {
        guard GameLayer.isOn else { return }
        let day = today
        // 沒存成就下次進來再開始，不跳提示。
        _ = updateAquarium { state in
            AquariumRules.start(&state, on: day)
        }
    }

    /// 更新進度：最深的深度、上次有飼料那晚誰來過、今天的飼料。順序不能換，先算完昨晚才給今天的。
    /// 同一份資料再叫幾次都一樣，沒有變就不會存。沒存成下次再算。
    func tickAquarium(_ counted: AquariumSnapshot) {
        guard GameLayer.isOn, aquarium.hasStarted else { return }
        let day = today
        let rows = myTransactions
        let calendar = days
        let night: String? = AquariumNight.due(aquarium, today: day)
        let nightTanks: [TankStatus] = night.map { tanks(on: $0) } ?? []
        _ = updateAquarium { state in
            AquariumRules.updateDeepest(&state, percent: counted.deepest)
            if let night {
                let last = Night(day: night, tanks: nightTanks, state: state)
                AquariumNight.settle(&state, night: last)
            }
            _ = AquariumRules.feed(&state, today: day, transactions: rows, days: calendar)
        }
    }

    /// 用珍珠打開固定缸或儲蓄深海。打開了震一下；沒打開（沒存成、珍珠不夠）回傳 false，珍珠不動。
    func openTank(_ tank: SpecialTank) -> Bool {
        let day = today
        let available = isTankAvailable(tank)
        var opened = false
        let saved = updateAquarium { state in
            opened = AquariumRules.open(tank, state: &state, available: available, on: day)
        }
        guard saved, opened else {
            Haptics.failed()
            return false
        }
        Haptics.saved()
        return true
    }

    /// 調缸：真的把預算從一類移到另一類，總預算不變，下個月沿用。
    /// 兩筆預算一次存，存成了畫面才變、才記「這個月調過幾次」。沒存成回傳 false，全部不動。
    func moveBudget(from: TankStatus, to: TankStatus, amount: Int) -> Bool {
        guard !loadFailed else { return false }
        let changes = Tanks.moveBudgets(
            from: from, to: to, amount: amount, month: today, ledgerId: currentLedgerId, now: Date()
        )
        guard !changes.isEmpty else { return false }
        do {
            try store.save(changes)
        } catch {
            fail(Words.Failure.saveToast)
            return false
        }
        allBudgets += changes
        changed()
        publish()
        let day = today
        // 預算已經改好了；這一步沒存成只是少記一次，不影響預算。
        _ = updateAquarium { state in
            AquariumRules.recordMove(&state, on: day)
        }
        Haptics.saved()
        return true
    }
}
