import FinanceCore

// 月結、每月訪客的字（白菜水族館第三段，多米 2026-12-20）。
// 訪客沒留下來不扣東西，字也不責備：只說這次游走了、之後還會再來。缸滿出來只講多了多少。
//
// 詞彙表（補）。文件定好的詞照用。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 月底回顧每一缸、拿珍珠 | 月結 | 結算、封存 |
// | 月結時魚去哪 | 放回大海 | 放生、清空 |
// | 每個月來一隻的魚 | 訪客 | 來賓、客人 |
// | 訪客條件做到 | 留下來 | 收服、獲得 |

extension Words {
    enum AquariumMonth {
        // 月結卡。

        /// 「11 月過完了」。month 是 yyyy-MM。
        static func over(_ month: String) -> String { "\(Days.shortMonth(of: month))過完了" }
        static let review = "回顧一下，把這個月的魚放回大海"

        // 月結視窗。

        static let closeTitle = "月結"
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

        /// 缸下面那一句：有沒有滿出來。
        static func result(_ tank: TankStatus) -> String {
            guard tank.hasBudget else { return "沒有訂預算" }
            if tank.left < 0 { return "滿出來了，多 \(Money.grouped(-tank.left))" }
            return "沒有滿出來，剩 \(Money.grouped(tank.left))"
        }

        /// 讀螢幕的人聽到的一缸：「飲食缸，花了 NT$5,520，預算 NT$6,000，沒有滿出來，剩 480」。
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
        static let earned = "月結拿到"
        static let saveFailed = "什麼都沒有變。手機空間可能不夠，清出空間後再按一次。"

        // 訪客。

        static func name(_ kind: Visitor.Kind) -> String {
            switch kind {
            case .puffer: return "節制河豚"
            case .seahorse: return "準時海馬"
            case .sunfish: return "勤快翻車魚"
            }
        }

        static func visitorTitle(_ kind: Visitor.Kind) -> String { "這個月的訪客：\(name(kind))" }

        /// 做到什麼會留下來。category 是河豚看的那一類。
        static func condition(_ kind: Visitor.Kind, category: String) -> String {
            switch kind {
            case .puffer: return "上個月\(category)花最多。這個月\(category)花得比上個月少，牠就會留下來。"
            case .seahorse: return "這個月對帳的次數比上個月多，牠就會留下來。"
            case .sunfish: return "這個月有記帳的日子比上個月多，牠就會留下來。"
            }
        }

        /// 目前的進度：上個月多少、這個月到今天多少。
        static func progress(_ progress: VisitorProgress, category: String) -> String {
            let before = progress.baseline
            let now = progress.now
            switch progress.kind {
            case .puffer:
                return "上個月\(category)花 \(Money.grouped(before))，這個月到今天 \(Money.grouped(now))"
            case .seahorse:
                return "上個月對帳 \(before) 次，這個月到今天 \(now) 次"
            case .sunfish:
                return "上個月記了 \(before) 天，這個月到今天 \(now) 天"
            }
        }

        /// 河豚還沒對過帳時的提醒。
        static let needsReconcile = "這個月對一次帳才算數"
        /// 訪客看的是另一本帳時。
        static func otherLedger(_ name: String) -> String { "看的是「\(name)」那本帳" }

        /// 整張訪客卡念成一段。條件那一句自己有句號，數字直接接在後面。
        static func visitorSpoken(_ visitor: MonthVisitor, notes: [String]) -> String {
            let kind = visitor.progress.kind
            let figures = [progress(visitor.progress, category: visitor.categoryName)] + notes
            return "\(visitorTitle(kind))，\(condition(kind, category: visitor.categoryName))"
                + figures.joined(separator: "，")
        }

        static func outcomeTitle(_ outcome: MonthVisitorOutcome) -> String {
            outcome.stayed ? "\(name(outcome.kind))留下來了" : "\(name(outcome.kind))這次游走了"
        }

        static func outcomeNote(_ outcome: MonthVisitorOutcome) -> String {
            outcome.stayed ? "圖鑑最下面的訪客簿裡看得到牠。" : "之後還會再來。"
        }

        // 訪客簿。

        static let bookEmpty = "還沒有訪客留下來"
        /// 「節制河豚，2026 年 11 月留下來」
        static func guestSpoken(_ kind: Visitor.Kind, month: String) -> String { "\(name(kind))，\(month)留下來" }
    }
}
