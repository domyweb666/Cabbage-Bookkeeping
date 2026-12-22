import Foundation

/// 儲蓄深海的深度。要掃全部紀錄，不要在畫面重畫時算。全部帳本一起算，刪掉的不算。
public struct AquariumSnapshot: Equatable, Sendable {
    /// 儲蓄深海現在的深度（0 到 100）。好幾本帳都在存就取最深的。
    public var depth = 0
    /// 最深到過多少：存起來的那個數字和現在的深度取大的。
    public var deepest = 0

    public init() {}

    /// 從全部帳本的資料算一次。
    public init(
        transactions: [Txn], reconciliations: [Reconciliation], goals: [SavingsGoal], state: AquariumState
    ) {
        self.init()
        for goal in goals where goal.deletedAt == nil {
            let percent = Depth.percent(goal: goal, transactions: transactions, reconciliations: reconciliations)
            depth = max(depth, percent)
        }
        deepest = max(state.deepest, depth)
    }
}
