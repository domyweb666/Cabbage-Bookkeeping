import FinanceCore

// 貼紙的字（多米 2026-12-15，2026-12-25 從「成就」改叫「貼紙」，程式裡的名字照舊）。名稱和條件用代號取；定義和門檻在 FinanceCore/Achievements.swift。
// 口氣照豆鍵：不用驚嘆號、不誇人、不催。條件那一句寫事情，一看就知道做什麼會拿到。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 做到一件事留下的紀念 | 貼紙，一張、兩張 | 成就、徽章、獎章、任務 |
// | 得到一張貼紙 | 拿到 | 解鎖、達成、獲得 |

extension Words {
    enum Achievements {
        static let title = "貼紙"
        static let pageHint = "灰色的還沒拿到，點一下看怎麼拿。"
        static let secretName = "？？？"
        static let secretCondition = "先不說，碰到了就知道。"
        static let notYet = "還沒拿到"
        static let isNew = "新拿到的"
        static let hasNew = "有新拿到的"
        static let bannerHint = "點一下去看"

        /// 「10／25」：設定頁那一列、每一區的標題右邊。
        static func score(_ got: Int, of total: Int) -> String { "\(got)／\(total)" }

        /// 貼紙最上面那一句。
        static func summary(_ got: Int, of total: Int) -> String {
            got == 0 ? "還沒拿到，共 \(total) 張" : "拿到 \(got) 張，共 \(total) 張"
        }

        /// 橫幅的大字：一張寫名稱，好幾張寫張數，不連跳好幾條。
        static func bannerTitle(_ achievements: [Achievement]) -> String {
            if achievements.count == 1, let one = achievements.first {
                return "拿到貼紙：\(name(one))"
            }
            return "拿到 \(achievements.count) 張貼紙"
        }

        /// 「2026/11/25 拿到」
        static func earned(on day: String) -> String {
            day.replacingOccurrences(of: "-", with: "/") + " 拿到"
        }

        /// 「244／500 筆」：累積型還沒拿到時寫數到哪了。
        static func count(_ value: Int, of achievement: Achievement) -> String {
            "\(Money.grouped(value))／\(Money.grouped(achievement.goal)) \(unit(of: achievement))"
        }

        private static func unit(of achievement: Achievement) -> String {
            switch achievement.category {
            case .records: "筆"
            case .days: "天"
            case .setup: "個"
            case .plan: "個月"
            }
        }

        /// 設定頁那一列給讀螢幕念的。
        static func rowSpoken(score: String, hasNew: Bool) -> String {
            [title, score, hasNew ? Self.hasNew : nil].compactMap { $0 }.joined(separator: "，")
        }

        /// 一格給讀螢幕念的：「一大缸，2026/11/25 拿到」「一間館，還沒拿到，記了 500 筆。244／500 筆」。
        static func spoken(_ achievement: Achievement, day: String?, progress: Int, isNew: Bool) -> String {
            var parts: [String] = []
            if let day {
                parts = [name(achievement), earned(on: day)]
                if isNew { parts.append(Self.isNew) }
            } else if achievement.secret {
                parts = ["秘密貼紙", notYet]
            } else {
                parts = [name(achievement), notYet, condition(achievement)]
                if achievement.isCumulative { parts.append(count(progress, of: achievement)) }
            }
            return parts.joined(separator: "，")
        }

        // MARK: - 分類

        static func categoryTitle(_ category: Achievement.Category) -> String {
            switch category {
            case .records: "記帳"
            case .days: "日子"
            case .setup: "打理"
            case .plan: "規劃"
            }
        }

        static func categorySubtitle(_ category: Achievement.Category) -> String {
            switch category {
            case .records: "一筆一筆記"
            case .days: "記了多久"
            case .setup: "弄成自己的樣子"
            case .plan: "預算和存錢"
            }
        }

        // MARK: - 每一個的名稱和條件

        static func name(_ achievement: Achievement) -> String {
            entries[achievement.id]?.name ?? achievement.id
        }

        static func condition(_ achievement: Achievement) -> String {
            entries[achievement.id]?.condition ?? ""
        }

        /// 秘密的沒拿到時不說名稱和條件。
        static func shownName(_ achievement: Achievement, earned: Bool) -> String {
            achievement.secret && !earned ? secretName : name(achievement)
        }

        static func shownCondition(_ achievement: Achievement, earned: Bool) -> String {
            achievement.secret && !earned ? secretCondition : condition(achievement)
        }

        private static let entries: [String: (name: String, condition: String)] = [
            "R01": ("開張", "記下第一筆。"),
            "R02": ("一小缸", "記了 10 筆。"),
            "R03": ("一大缸", "記了 100 筆。"),
            "R04": ("一間館", "記了 500 筆。"),
            "R05": ("一片海", "記了 1,000 筆。"),
            "R06": ("寫清楚", "有寫備註的紀錄，加起來 20 筆。"),
            "R07": ("想起來了", "補記了一筆以前的日子。"),
            "R08": ("大採買", "同一天記了 10 筆。"),
            "R09": ("一塊錢也是錢", "記了一筆 1 元的。"),
            "D01": ("常來", "有記帳的日子，加起來 7 天。"),
            "D02": ("熟客", "有記帳的日子，加起來 30 天。中間隔幾天都算。"),
            "D03": ("老主顧", "有記帳的日子，加起來 100 天。中間隔幾天都算。"),
            "D04": ("自己人", "有記帳的日子，加起來 365 天。中間隔幾天都算。"),
            "D05": ("滿月", "第一次記帳到今天，滿 30 天。"),
            "D06": ("週年", "第一次記帳到今天，滿一年。"),
            "S01": ("自己的口味", "自己加了一個分類。"),
            "S02": ("月月報到", "設了一項固定支出。"),
            "S03": ("另起一本", "開了第二本帳本。"),
            "S04": ("嗶一下", "掃發票記了一筆。"),
            "S05": ("留一手", "匯出過一次紀錄。"),
            "S06": ("潛到海底", "長按設定頁最下面的版本號。"),
            "P01": ("心裡有數", "訂了每月預算。"),
            "P02": ("剛剛好", "有一個過完的月份，支出沒超過預算。"),
            "P03": ("小豬公", "開始存一筆錢。"),
            "P04": ("存到了", "存錢存到訂的金額。"),
        ]
    }
}
