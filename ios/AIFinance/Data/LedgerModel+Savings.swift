import FinanceCore
import Foundation

// 存錢的動作（2026-12-22 從 LedgerModel.swift 搬出來，那個檔到行數上限了）。

extension LedgerModel {
    /// 在目前這本開始存錢，從今天起算。這本原本有一個進行中的，就換成新的。
    func startSavings(name: String, target: Int, endsOn: String) -> Bool {
        guard !loadFailed, target > 0 else { return false }
        var changes: [SavingsGoal] = []
        if var old = savingsGoal {
            old.deletedAt = Date()
            changes.append(old)
        }
        changes.append(SavingsGoal(
            ledgerId: currentLedgerId, name: name, target: target, startsOn: today, endsOn: endsOn, createdAt: Date()
        ))
        return writeGoals(changes)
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
