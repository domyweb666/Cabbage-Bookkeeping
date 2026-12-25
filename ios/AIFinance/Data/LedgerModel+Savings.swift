import FinanceCore
import Foundation

// 存錢的動作（2026-12-22 從 LedgerModel.swift 搬出來，那個檔到行數上限了）。

extension LedgerModel {
    /// 目前這本每個存錢目標存到哪裡，先開始的排前面。第一個就是 savingsGoal。
    /// 錢先算給前面的，滿了再算下一個（FinanceCore 的 SavingsBoard）。
    var savingsRows: [SavingsRow] {
        SavingsBoard.rows(
            goals: allGoals, ledger: currentLedgerId, transactions: transactions, today: today, days: days
        )
    }

    /// 目前這本還能不能再加一個存錢目標。沒買完整版只能有一個；退款之後已經開的照樣存，只是不能再加。
    var canAddSavings: Bool {
        SavingsBoard.canAdd(
            active: SavingsBoard.ordered(in: allGoals, ledger: currentLedgerId).count,
            unlocked: FullVersion.shared.isUnlocked
        )
    }

    /// 在目前這本開始存錢，從今天起算。replacing 是要換掉的那一個（「再存一次」）；
    /// 沒帶就換掉這本原本進行中的那一個，跟以前一樣。
    func startSavings(name: String, target: Int, endsOn: String, replacing: SavingsGoal? = nil) -> Bool {
        guard !loadFailed, target > 0 else { return false }
        var changes: [SavingsGoal] = []
        let replaced = replacing.flatMap { asked in allGoals.first { $0.id == asked.id && $0.deletedAt == nil } }
        let leaving: SavingsGoal? = replacing == nil ? savingsGoal : replaced
        if var old = leaving {
            old.deletedAt = Date()
            changes.append(old)
        }
        changes.append(SavingsGoal(
            ledgerId: currentLedgerId, name: name, target: target, startsOn: today, endsOn: endsOn, createdAt: Date()
        ))
        return writeGoals(changes)
    }

    /// 再加一個，原本的都留著（完整版）。從今天起算，排在最後面。
    func addSavings(name: String, target: Int, endsOn: String) -> Bool {
        guard !loadFailed, target > 0, canAddSavings else { return false }
        return writeGoals([SavingsGoal(
            ledgerId: currentLedgerId, name: name, target: target, startsOn: today, endsOn: endsOn, createdAt: Date()
        )])
    }

    /// 改名字、金額、日子。開始那天不變。
    func updateSavings(_ goal: SavingsGoal, name: String, target: Int, endsOn: String) -> Bool {
        guard !loadFailed, target > 0 else { return false }
        // 畫面開著時對方可能改過：只換自己動過的。
        guard let now = allGoals.first(where: { $0.id == goal.id }), now.deletedAt == nil else { return false }
        return writeGoals([now.changed(
            name: name == goal.name ? now.name : name, target: target == goal.target ? now.target : target,
            endsOn: endsOn == goal.endsOn ? now.endsOn : endsOn
        )])
    }

    /// 不存了。紀錄不動。
    func stopSavings(_ goal: SavingsGoal) -> Bool {
        guard !loadFailed else { return false }
        guard var gone = allGoals.first(where: { $0.id == goal.id }) else { return false }
        gone.deletedAt = Date()
        do {
            try store.save([gone])
        } catch {
            Haptics.failed()
            return false
        }
        upsertGoal(gone)
        changed()
        publish()
        Haptics.deleted()
        return true
    }

    private func writeGoals(_ goals: [SavingsGoal]) -> Bool {
        do {
            try store.save(goals)
        } catch {
            Haptics.failed()
            return false
        }
        for goal in goals { upsertGoal(goal) }
        changed()
        publish()
        Haptics.saved()
        return true
    }

    private func upsertGoal(_ goal: SavingsGoal) {
        if let i = allGoals.firstIndex(where: { $0.id == goal.id }) {
            allGoals[i] = goal
        } else {
            allGoals.append(goal)
        }
    }
}
