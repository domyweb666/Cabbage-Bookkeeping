import FinanceCore

// 記一筆畫面上跟水族館有關的字：這筆拿什麼、材料對到哪一組分類、第一次記某個分類的小卡（多米 2026-12-25）。
// 材料和館的名字在 Words.Museum，分組的名字在 Words.Bid。

extension Words {
    enum EntryMaterials {
        // 分類標題旁邊那一句。

        /// 「這筆拿 2 份海藻」
        static func gain(_ count: Int, _ kind: MuseumKind?) -> String {
            "這筆拿 \(count) 份\(Museum.material(kind))"
        }

        /// 「修缸的材料還差 1 份。」「修缸的材料就夠了。」開館不收材料，那一種現在不會出現。
        static func goal(_ goal: MuseumEntryGoal) -> String {
            switch goal {
            case .build(let left): return needs(MuseumHall.buildTitle, left)
            case .openHall(let hall, let left): return needs("開\(Museum.hall(hall))", left)
            }
        }

        /// 畫面上接在「這筆拿 2 份海藻」後面的短句：「，修缸還差 4 份」。
        static func goalShort(_ goal: MuseumEntryGoal) -> String {
            switch goal {
            case .build(let left): return left > 0 ? "，\(MuseumHall.buildTitle)還差 \(left) 份" : "，\(MuseumHall.buildTitle)夠了"
            case .openHall(let hall, let left):
                return left > 0 ? "，開\(Museum.hall(hall))還差 \(left) 份" : "，開\(Museum.hall(hall))夠了"
            }
        }

        private static func needs(_ what: String, _ left: Int) -> String {
            left > 0 ? "\(what)的材料還差 \(left) 份。" : "\(what)的材料就夠了。"
        }

        /// 今天第四筆起、按過「今天沒花錢」。
        static let full = "今天的材料拿滿了"

        // 材料對到哪一組分類。

        /// 標題旁邊的小字：拿這種材料的是哪一組分類。
        static func group(_ kind: MuseumKind?, isIncome: Bool) -> String {
            guard let kind else { return isIncome ? "收入" : "其他" }
            let group = WeeklyBidGroup.allCases.first { MuseumKind(group: $0.categoryGroup) == kind }
            return group.map { Bid.name($0) } ?? ""
        }

        /// 標題給讀螢幕念的：「海藻，吃喝」
        static func sectionSpoken(_ kind: MuseumKind?, isIncome: Bool) -> String {
            "\(Museum.material(kind))，\(group(kind, isIncome: isIncome))"
        }

        // 第一次記某個分類時跳的小卡。

        static let newFish = "新的記帳小魚"
        /// 「牠是你第一次記咖啡來的。」換一行「現在可以用 10 張門票放進缸裡。」
        static func newFishNote(_ category: String, tickets: Int) -> String {
            "牠是你第一次記\(category)來的。\n現在可以用 \(tickets) 張門票放進缸裡。"
        }
    }
}
