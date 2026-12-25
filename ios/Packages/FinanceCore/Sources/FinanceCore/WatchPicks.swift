import Foundation

/// 手錶上放哪幾個分類。手錶畫面小，最多八個。
public enum WatchPicks {
    /// 看最近幾天的紀錄來挑。
    public static let lookbackDays = 60

    /// 從記一筆顯示的支出分類裡挑：最近記過的優先（記得多的先選），不夠八個再照格子的順序補。
    /// 挑出來的照記一筆格子的順序排，位置才不會記一筆就換一次。
    /// shown：記一筆顯示的支出分類，照使用者排的順序。rows：現在這本帳的紀錄。
    public static func categories(
        shown: [TxCategory], rows: [Txn], today: String, days: Days, limit: Int = WatchContext.maxCategories
    ) -> [WatchCategory] {
        let choices = shown.filter { $0.kind == .expense }
        guard choices.count > limit else { return choices.map(watchCategory) }
        let since = days.adding(days: -lookbackDays, to: today)
        var counts: [UUID: Int] = [:]
        for row in rows where row.deletedAt == nil && row.type == .expense && row.occurredOn >= since {
            counts[row.categoryId, default: 0] += 1
        }
        // 記得多的在前；一樣多（包括都沒記過）照格子的順序。
        let ranked = choices.enumerated().sorted { a, b in
            let left = counts[a.element.id] ?? 0
            let right = counts[b.element.id] ?? 0
            return left == right ? a.offset < b.offset : left > right
        }
        let picked = Set(ranked.prefix(max(limit, 0)).map(\.element.id))
        return choices.filter { picked.contains($0.id) }.map(watchCategory)
    }

    static func watchCategory(_ category: TxCategory) -> WatchCategory {
        WatchCategory(id: category.id, name: category.name, icon: category.icon, tint: tintName(category.tint))
    }

    /// 色塊組別在兩邊傳的名字。改了舊版手錶會認不得，變成灰色。
    static func tintName(_ tint: CategoryTint) -> String {
        switch tint {
        case .food: "food"
        case .transport: "transport"
        case .home: "home"
        case .shopping: "shopping"
        case .other, .income: "other"
        }
    }
}
