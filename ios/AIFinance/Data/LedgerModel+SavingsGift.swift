import FinanceCore
import Foundation
import Observation

// 存錢存到了送一條魚（多米 2026-12-25）。免費版也有。規則在 FinanceCore 的 MuseumSavings.swift。
// 送過哪幾個目標記在 MuseumState.gifted，跟魚同一次存檔：沒存成就當沒送，下次打開再補。
// 舊存檔裡已經存到的目標，第一次打開新版時補送一次。

extension LedgerModel {
    /// 全部帳本裡存到了、還沒送過魚的，各送一條進「收起來的魚」。再叫幾次都一樣。
    /// 水族館關著、館還沒開、沒存成都不送。
    func giveSavingsFish() {
        guard MuseumLayer.isOn, !loadFailed else { return }
        // 大多數時候沒有在存錢，或都送過了：不用算。
        let known = Set(museum.gifted)
        let waiting = allGoals.filter { $0.deletedAt == nil && !known.contains($0.id.uuidString) }
        guard !waiting.isEmpty else { return }
        let reached = SavingsBoard.reached(goals: allGoals, transactions: allTransactions)
        guard MuseumRules.owesSavingsFish(museum, reached: reached) else { return }
        var fish: [String] = []
        let saved = updateMuseum { state in
            fish = MuseumRules.giveSavingsFish(&state, reached: reached)
            return !fish.isEmpty
        }
        if saved, !fish.isEmpty { SavingsGifts.shared.add(fish) }
    }

    /// 這個目標存到了會送哪一種魚（MuseumFish.id）。goal 是 nil 代表還沒開始存。
    /// 送過了、水族館關著都是 nil。存到了沒、過了那天沒，由叫的人看。
    func savingsGift(for goal: SavingsGoal?) -> String? {
        guard MuseumLayer.isOn, !loadFailed else { return nil }
        let gifted = museum.gifted
        if let goal, gifted.contains(goal.id.uuidString) { return nil }
        return MuseumRules.savingsFish(after: gifted.count)
    }
}

/// 剛送的魚，等著跳小卡。只放在記憶體：小卡沒看到就關 app 的話魚還是在，只是不再跳。
@MainActor
@Observable
final class SavingsGifts {
    static let shared = SavingsGifts()

    /// 還沒跳過小卡的魚（MuseumFish.id）。
    private(set) var pending: [String] = []
    /// 每多一批就加一，小卡那邊靠它知道要重新排隊。
    private(set) var pendingSerial = 0

    private init() {}

    func add(_ fish: [String]) {
        guard !fish.isEmpty else { return }
        pending += fish
        pendingSerial += 1
    }

    /// 小卡要跳了，全部拿走。
    func takePending() -> [String] {
        let fish = pending
        pending = []
        return fish
    }
}
