import FinanceCore
import Foundation

/// 成就看全部帳本，換到哪一本都一樣。
extension LedgerModel {
    var achievements: [Achievement] {
        BaicaiAchievements.all(transactions: allTransactions, budgets: allBudgets, today: today, days: days)
    }
}

/// 慶祝過哪些成就，記在手機上（只有成就的名字，沒有紀錄內容）。
/// 第一次打開時把已經拿到的都當成看過，不會一次跳一堆。
enum AchievementSeen {
    static let storageKey = "baicai.achievementsSeen"

    static var ids: Set<String>? {
        get { UserDefaults.standard.stringArray(forKey: storageKey).map(Set.init) }
        set { UserDefaults.standard.set(newValue.map { Array($0).sorted() }, forKey: storageKey) }
    }
}
