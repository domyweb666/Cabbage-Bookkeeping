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

    /// 月結：記下這個月結過了、給自選材料。回傳拿到幾份；舊水族館（-oldAquarium）是幾顆珍珠。
    /// 沒存成回 nil，並跳出沒存成的提示，什麼都不動。已經結過的回 0，也不震。
    func closeMonth(_ month: String) -> Int? {
        guard monthLayerOn else { return nil }
        let isMuseum = MuseumLayer.isOn
        // 先把存檔換好、今天的材料補好。
        if isMuseum { tickMuseum() }
        let day = today
        var gained = 0
        let saved = updateAquarium { state in
            guard isMuseum else {
                gained = MonthClose.close(month: month, state: &state, on: day)
                return
            }
            // 順序不能反：換存檔時會把結過的月份抄過去，先月結再換的話，這個月會被當成已經給過。
            var next = MuseumUpgrade.museum(state.museum, from: state, on: day)
            var params = AquariumParams.standard
            params.pearlsPerMonthClose = 0
            _ = MonthClose.close(month: month, state: &state, on: day, params: params)
            gained = MuseumRules.creditMonthClose(&next, month: month, on: day)
            state.museum = next
        }
        guard saved else {
            fail(loadFailed ? Words.Failure.loadToast : Words.Failure.saveToast)
            return nil
        }
        if gained > 0 { Haptics.saved() }
        return gained
    }
}
