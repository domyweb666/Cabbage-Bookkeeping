import FinanceCore

// 帳本每天的標題、沒記的日子、月曆、存錢送魚的字（多米 2026-12-25 介面重新規劃，還是草稿）。
// 材料和魚的名字在 Words.Museum。

extension Words {
    enum LedgerDay {
        // 沒有帳的日子。

        static let closed = "這天沒記，館沒開"
        /// 連續幾天都沒記，合成一列。
        static func closedRun(_ days: Int) -> String { "這 \(days) 天沒記，館沒開" }
        static func span(from first: String, to last: String) -> String { "\(Days.slash(first)) 到 \(Days.slash(last))" }
        static let noSpend = "這天沒花錢"

        // 共用帳本，那天都是別人記的。

        static func noMaterials(by name: String) -> String { "\(Shared.wrote(name))，沒有材料" }
        static let noMaterialsByOthers = "別人記的，沒有材料"
        static let sharedNote = "別人在共用帳本記的帳，不會給你材料。"

        /// 標題上那排圖示念出來：「拿到海藻 2 份、礁石 1 份，門票 61 張」。
        static func gained(_ marks: [(name: String, count: Int)], tickets: Int) -> String {
            var parts: [String] = []
            if !marks.isEmpty {
                parts.append("拿到" + marks.map { "\($0.name) \($0.count) 份" }.joined(separator: "、"))
            }
            if tickets > 0 { parts.append("門票 \(Money.grouped(tickets)) 張") }
            return parts.joined(separator: "，")
        }

        // 月曆。

        static let calendar = "看月曆"
        static let lastMonth = "上個月"
        static let nextMonth = "下個月"
        static let closedShort = "沒開"
        static let noSpendShort = "沒花錢"

        /// month 是那個月任何一天。這個月說「這個月」，以前的說幾月，月中才開始有紀錄的說從哪天起。
        static func opened(_ open: MuseumMonthOpen, month: String, today: String) -> String {
            let when: String
            if let since = open.since {
                when = "\(Days.slash(since)) 起"
            } else {
                when = month.prefix(7) == today.prefix(7) ? "這個月" : "\(Days.shortMonth(of: month))"
            }
            return "\(when)館開了 \(open.count) 天"
        }
        static func missed(_ count: Int) -> String { "有 \(count) 天沒記" }

        /// 月曆的一格念出來。
        static func cell(_ day: String, isToday: Bool, note: String) -> String {
            (isToday ? "今天，" : "") + "\(Days.slash(day))，\(note)"
        }
        static func spent(_ amount: Int) -> String { "花了 \(Money.format(amount))" }
        static func earned(_ amount: Int) -> String { "收入 \(Money.format(amount))" }
        static let empty = "沒有紀錄"

        // 存錢送魚。

        static func gift(_ fish: String) -> String { "存到就送\(Museum.fish(fish))" }
        static let gifts = "存到就送魚"
        static let giftsNote = "每存到一筆，就送一條深海魚。魚先收著，到水族館點魚缸就能放進去。"

        static let switchLedger = "換帳本"
    }
}
