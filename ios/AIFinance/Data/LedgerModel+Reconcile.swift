import FinanceCore
import Foundation

// 帳戶餘額與每週對帳（白菜水族館第一段，多米 2026-12-20）。對帳是工具功能，水族館關掉也照樣能對。
// 一本帳一個餘額：輸入銀行 app 上的真實餘額，跟「上次的餘額加上這段期間記的收入減支出」比。
// 算法在 FinanceCore 的 Reconcile.swift；水族館的進度（飼料、珍珠）全 app 一份，規則在 AquariumRules。

/// 一次對帳存好之後的結果，結果畫面用。
struct ReconcileOutcome: Equatable {
    /// 第一次對帳：只記下餘額，沒有差額可以比。
    let isFirst: Bool
    /// 這次輸入的真實餘額。
    let balance: Int
    /// 補之前差多少（真實餘額減帳上算的）。對上了、第一次都是 0。
    let difference: Int
    /// 補差額的那一筆。對上了、第一次是 nil。
    let adjustment: Txn?
    /// 這次拿到幾顆珍珠。只有舊水族館（-oldAquarium）才有，其他都是 0。
    let pearls: Int
    /// 這次拿到幾份自選材料（經營水族館）。水族館關著、這一週拿過了、材料沒存成都是 0。
    let materials: Int
    /// 對帳前、對帳後儲蓄深海到百分之幾。經營水族館、水族館關著、深海還沒打開、這本帳沒有進行中的存錢，兩個都是 nil。
    let depthBefore: Int?
    let depthAfter: Int?
}

extension LedgerModel {
    /// 目前這本帳還在的紀錄，收入減支出。
    var bookNet: Int { Reconcile.bookNet(of: transactions, ledger: currentLedgerId) }

    /// 目前這本最後一次對帳。沒對過是 nil。
    var lastReconciliation: Reconciliation? { Reconcile.latest(in: reconciliations, ledger: currentLedgerId) }

    /// 目前這本對過帳沒有。
    var hasReconciled: Bool { !reconciliations.isEmpty }

    /// 目前這本這一週（週一到週日）對過了沒。
    var reconciledThisWeek: Bool {
        Reconcile.doneThisWeek(reconciliations, ledger: currentLedgerId, today: today, days: days)
    }

    /// 帳上算出來現在應該有多少。沒對過是 nil。
    var expectedBalance: Int? { Reconcile.expected(latest: lastReconciliation, bookNet: bookNet) }

    /// 輸入真實餘額之後，跟帳上比的結果。只是算，不存。
    func reconcileCheck(actual: Int) -> ReconcileCheck {
        Reconcile.check(actual: actual, latest: lastReconciliation, bookNet: bookNet)
    }

    /// 完成對帳：存一筆對帳紀錄；有差額就同時補一筆（少了記支出「其他」，多了記收入「其他收入」），兩個一次存。
    /// 水族館開著就給這一週的自選材料。回傳這次的結果；沒存成回 nil，並跳出沒存成的提示。
    /// 震動在這裡：第一次只是記下餘額，用記好的那一下；之後差額歸零用「保險箱對上」的那一下。一個動作只震一次。
    func reconcile(actual: Int) -> ReconcileOutcome? {
        guard !loadFailed else {
            fail(Words.Failure.loadToast)
            return nil
        }
        let check = reconcileCheck(actual: actual)
        let now = Date()
        let depthBefore = savingsDepth
        // 補差額的那一筆不走 add：不另外震、不跳「記好了」的提示條，結果畫面自己會講。
        let row = Reconcile.adjustment(for: check, day: today, note: Words.Reconcile.adjustmentNote).map {
            Txn(fields: $0, createdAt: now, timeZone: days.timeZone.identifier, ledgerId: currentLedgerId)
        }
        // 下次對帳的起點：含剛補的這一筆。
        let rows = row.map { transactions + [$0] } ?? transactions
        let record = Reconciliation(
            ledgerId: currentLedgerId, day: today, balance: actual,
            bookNet: Reconcile.bookNet(of: rows, ledger: currentLedgerId),
            difference: check.difference, adjustmentId: row?.id, createdAt: now
        )
        do {
            try store.save(record, with: row)
        } catch {
            fail(Words.Failure.saveToast)
            return nil
        }
        allReconciliations.append(record)
        if let row { allTransactions.append(row) }
        changed()
        publish()
        let depthAfter = savingsDepth
        // 帳已經存好了，下面沒存成也不影響對帳。
        let isMuseum = MuseumLayer.isOn
        let materials = isMuseum ? creditMuseumReconcile() : 0
        let pearls = isMuseum ? 0 : creditReconcile(depth: depthAfter)
        let showsDepth = GameLayer.isOn && !isMuseum && aquarium.isOpen(.deep)
        if check.isFirst {
            Haptics.saved()
        } else {
            Haptics.vaultMatched()
            Sounds.vaultClick()
        }
        return ReconcileOutcome(
            isFirst: check.isFirst, balance: actual, difference: check.difference, adjustment: row,
            pearls: pearls, materials: materials,
            depthBefore: showsDepth ? depthBefore : nil, depthAfter: showsDepth ? depthAfter : nil
        )
    }

    /// 改水族館的進度（飼料、珍珠、圖鑑、造景都在裡面）。先存進手機，成功了畫面才變。
    /// 狀態沒變就不存，回傳 true；沒存成回傳 false，進度不動。這裡不震、不跳提示，由呼叫的地方決定。
    func updateAquarium(_ change: (inout AquariumState) -> Void) -> Bool {
        guard !loadFailed else { return false }
        var next = aquarium
        change(&next)
        guard next != aquarium else { return true }
        do {
            try store.save(next)
        } catch {
            return false
        }
        adoptAquarium(next)
        return true
    }

    /// 這本帳進行中的存錢現在到百分之幾，照最後一次對帳為止的紀錄算。沒有在存錢是 nil。
    private var savingsDepth: Int? {
        savingsGoal.map { Depth.percent(goal: $0, transactions: transactions, reconciliations: reconciliations) }
    }

    /// 舊水族館對帳完成給珍珠：水族館開著才給，一週一次。回傳拿到幾顆。順手記下最深到過多少（depth 是對完之後的深度）。
    /// 水族館還沒開始的話，從這一天算開始（第二段的水族館頁做好之後，通常在那之前就開始了）。
    /// 珍珠沒存成不影響對帳，這次算沒拿到，這一週再對一次還拿得到。
    private func creditReconcile(depth: Int?) -> Int {
        guard GameLayer.isOn else { return 0 }
        var gained = 0
        let saved = updateAquarium { state in
            AquariumRules.start(&state, on: today)
            gained = AquariumRules.creditReconcile(&state, day: today, days: days)
            if let depth { AquariumRules.updateDeepest(&state, percent: depth) }
        }
        return saved ? gained : 0
    }
}
