import FinanceCore
import Foundation

// 月結和每月訪客的動作（白菜水族館第三段，多米 2026-12-20）。
// 算法在 FinanceCore 的 AquariumMonth.swift（月結）和 AquariumVisitors.swift（訪客），這裡只管拿哪些資料、存起來。
// 全部都要水族館開著、而且已經開始才動；關掉的時候什麼都不算、不存。

/// 這個月的訪客，訪客卡用。
struct MonthVisitor: Equatable {
    let progress: VisitorProgress
    /// 河豚看的是哪一類。其他兩種用不到。
    let categoryName: String
    /// 出題的那本帳跟現在看的這本不同時，寫是哪一本。同一本是 nil。
    let otherLedgerName: String?
}

/// 過完的那個月訪客留下來沒有，月結視窗用。
struct MonthVisitorOutcome: Equatable {
    let kind: Visitor.Kind
    let stayed: Bool
}

extension LedgerModel {
    /// 水族館開著，而且已經開始。
    private var monthLayerOn: Bool { GameLayer.isOn && aquarium.hasStarted }

    /// 結算過完的月份的訪客，再請這個月的訪客來（看目前這本帳）。水族館頁出現時叫，要排在「水族館開始」之後。
    /// 一天叫幾次都可以：沒有變就不存。沒存成就照舊，下次進來再算，這裡不跳提示。
    func refreshAquariumMonth() {
        guard monthLayerOn else { return }
        _ = updateAquarium { state in
            Visitors.settle(
                &state, today: today, transactions: allTransactions, reconciliations: allReconciliations,
                book: book, days: days
            )
            Visitors.arrive(
                &state, today: today, ledger: currentLedgerId, transactions: allTransactions,
                reconciliations: allReconciliations, book: book, days: days
            )
        }
    }

    // MARK: - 月結

    /// 現在可以月結的那個月（yyyy-MM）。沒有就是 nil。
    var pendingMonthClose: String? {
        guard monthLayerOn, !loadFailed else { return nil }
        return MonthClose.pending(today: today, state: aquarium, transactions: allTransactions, days: days)
    }

    /// 月結：記下這個月結過了、給珍珠、結算那個月的訪客，一次存。回傳拿到幾顆珍珠。
    /// 沒存成回 nil，並跳出沒存成的提示，什麼都不動。已經結過的回 0，也不震。
    func closeMonth(_ month: String) -> Int? {
        guard monthLayerOn else { return nil }
        var pearls = 0
        let saved = updateAquarium { state in
            pearls = MonthClose.close(month: month, state: &state, on: today)
            Visitors.settle(
                &state, today: today, transactions: allTransactions, reconciliations: allReconciliations,
                book: book, days: days
            )
        }
        guard saved else {
            fail(loadFailed ? Words.Failure.loadToast : Words.Failure.saveToast)
            return nil
        }
        if pearls > 0 { Haptics.saved() }
        return pearls
    }

    // MARK: - 訪客

    /// 這個月的訪客和目前的進度。還沒來、沒有訪客是 nil。
    var monthVisitor: MonthVisitor? {
        guard monthLayerOn, !loadFailed else { return nil }
        guard let record = aquarium.visitors[String(today.prefix(7))] else { return nil }
        var otherLedger: String?
        if !record.belongs(to: currentLedgerId) {
            otherLedger = ledgerList.first { $0.id == record.ledgerKey }?.name
        }
        return MonthVisitor(
            progress: visitorProgress(record, month: today),
            categoryName: book.find(record.categoryId)?.name ?? Words.Ledger.otherCategory,
            otherLedgerName: otherLedger
        )
    }

    /// 某個過完的月份（yyyy-MM）訪客留下來沒有。那個月沒有訪客是 nil。
    /// 還沒結算的照結算會用的同一個算法先算，月結按下去結果不會變。
    func visitorOutcome(month: String) -> MonthVisitorOutcome? {
        guard let record = aquarium.visitors[month] else { return nil }
        let stayed = record.stayed ?? visitorProgress(record, month: month).willStay
        return MonthVisitorOutcome(kind: record.kind, stayed: stayed)
    }

    private func visitorProgress(_ record: VisitorRecord, month: String) -> VisitorProgress {
        Visitors.current(
            record, month: month, transactions: allTransactions, reconciliations: allReconciliations,
            book: book, days: days
        )
    }
}
