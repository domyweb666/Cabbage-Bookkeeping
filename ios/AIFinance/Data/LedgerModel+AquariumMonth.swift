import FinanceCore
import Foundation

// 月結的動作（白菜水族館第三段，多米 2026-12-20）。
// 算法在 FinanceCore 的 AquariumMonth.swift，這裡只管拿哪些資料、存起來。
// 全部都要水族館開著、而且已經開始才動；關掉的時候什麼都不算、不存。

extension LedgerModel {
    /// 水族館開著，而且已經開始。
    private var monthLayerOn: Bool { GameLayer.isOn && aquarium.hasStarted }

    // MARK: - 月結

    /// 現在可以月結的那個月（yyyy-MM）。沒有就是 nil。
    var pendingMonthClose: String? {
        guard monthLayerOn, !loadFailed else { return nil }
        return MonthClose.pending(today: today, state: aquarium, transactions: allTransactions, days: days)
    }

    /// 月結：記下這個月結過了、給珍珠。回傳拿到幾顆珍珠。
    /// 沒存成回 nil，並跳出沒存成的提示，什麼都不動。已經結過的回 0，也不震。
    func closeMonth(_ month: String) -> Int? {
        guard monthLayerOn else { return nil }
        var pearls = 0
        let saved = updateAquarium { state in
            pearls = MonthClose.close(month: month, state: &state, on: today)
        }
        guard saved else {
            fail(loadFailed ? Words.Failure.loadToast : Words.Failure.saveToast)
            return nil
        }
        if pearls > 0 { Haptics.saved() }
        return pearls
    }
}
