import FinanceCore

// 月結的字（白菜水族館第三段，多米 2026-12-20）。
// 字不責備：花超過只講超出多少。
//
// 詞彙表（補）。文件定好的詞照用。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 月底回顧每一缸、拿珍珠 | 月結 | 結算、封存 |
// | 月結時魚去哪 | 放回大海 | 放生、清空 |

extension Words {
    enum AquariumMonth {
        // 月結卡。

        /// 「11 月過完了」。month 是 yyyy-MM。
        static func over(_ month: String) -> String { "\(Days.shortMonth(of: month))過完了" }
        static let review = "回顧一下，把這個月的魚放回大海"

        // 月結視窗。

        static let closeTitle = "上個月花了多少"
        static let tanks = "每一缸花了多少"
        static let release = "把這個月的魚放回大海"
        /// 有好幾本帳的時候，寫下面是哪一本的缸。
        static func ledger(_ name: String) -> String { "這是「\(name)」的缸。" }

        /// 缸的名字：「飲食缸」。只訂了總預算（或沒訂）的那一缸叫「整個月」。
        static func tankName(_ tank: TankStatus) -> String {
            guard let category = tank.category else { return "整個月" }
            return "\(category.name)缸"
        }

        /// 缸右邊的數字：「5,520 / 6,000」。沒訂預算只寫花了多少。
        static func amounts(_ tank: TankStatus) -> String {
            let spent = Money.grouped(tank.spent)
            return tank.hasBudget ? "\(spent) / \(Money.grouped(tank.budget))" : spent
        }

        /// 缸下面那一句：有沒有花超過。
        static func result(_ tank: TankStatus) -> String {
            guard tank.hasBudget else { return "沒有訂預算" }
            if tank.left < 0 { return "花超過了，多花 \(Money.grouped(-tank.left))" }
            return "沒有花超過，還剩 \(Money.grouped(tank.left))"
        }

        /// 讀螢幕的人聽到的一缸：「飲食缸，花了 NT$5,520，預算 NT$6,000，沒有花超過，還剩 480」。
        static func spoken(_ tank: TankStatus) -> String {
            var parts = [tankName(tank), "花了 \(Money.format(tank.spent))"]
            if tank.hasBudget { parts.append("預算 \(Money.format(tank.budget))") }
            parts.append(result(tank))
            return parts.joined(separator: "，")
        }

        // 月結之後。

        static let released = "魚都回到大海了"
        /// 「11 月的紀錄都還在。」
        static func kept(_ month: String) -> String { "\(Days.shortMonth(of: month))的紀錄都還在。" }
        static let earned = "看完拿到"
        static let saveFailed = "什麼都沒有變。手機空間可能不夠，清出空間後再按一次。"
    }
}
