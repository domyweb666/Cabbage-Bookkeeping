import FinanceCore
import Foundation

// 晚上放飼料、隔天早上看誰來過的字（多米 2026-12-22）。
// 魚不會餓、不會走：沒放飼料的那天只說怎麼放，不催也不嚇人。

extension Words {
    enum NightFeed {
        static let someoneCame = "昨晚有魚來過"
        /// 主畫面小魚缸下面那一行。
        static let homeHint = "昨晚有魚來過，點進來看是誰"

        // 地圖上那張卡。

        /// 按鈕上面那句。好幾晚沒看就寫幾晚。
        static func waiting(_ count: Int) -> String {
            count > 1 ? "有 \(count) 晚還沒看是誰" : "還不知道是誰"
        }
        static let look = "看看是誰"

        static let tonight = "今晚的飼料放在"
        static let tomorrow = "明天早上看誰來過。"
        static let notYet = "今晚還沒有飼料"
        static let howToFeed = "記一筆就有。今天沒花錢，按下面這顆也算。"
        static let noSpending = "今天沒花錢"
        static let saveFailed = "什麼都沒有變。手機空間可能不夠，清出空間後再按一次。"

        /// 放得了飼料的地方叫什麼。tanks 是現在的日常缸；那一缸不在了是 nil。
        static func spotName(_ id: String, tanks: [TankStatus]) -> String? {
            if let special = SpecialTank(rawValue: id) {
                return special == .fixed ? Words.Aquarium.fixedTitle : Words.Aquarium.deepTitle
            }
            return tanks.first { $0.id == id }.map { Words.Aquarium.tankName($0) }
        }

        /// 選單裡的一項：「飲食缸，水剩 60%」。
        static func choice(_ spot: NightSpot, tanks: [TankStatus]) -> String {
            let name: String = spotName(spot.id, tanks: tanks) ?? ""
            guard tanks.first(where: { $0.id == spot.id })?.hasBudget == true else { return name }
            return "\(name)，水剩 \(spot.water)%"
        }

        static func baitSpoken(_ name: String) -> String { "\(tonight)\(name)，點兩下換一缸" }

        // 水位換方向的說明，只給舊玩法玩過的人看一次。

        static let waterTitle = "水位換了方向"
        static let waterNote = "缸裡的水現在是還剩下的錢，花多少就少多少。之前養的魚都還在。"
        static let gotIt = "知道了"

        // 揭曉。

        static let revealTitle = "昨晚誰來過"
        static let nobody = "這一晚沒有魚來"

        /// 「12/21 晚上，飲食缸」
        static func place(night: String, spot: String?) -> String {
            let day: String = night.dropFirst(5).replacingOccurrences(of: "-", with: "/")
            return spot.map { "\(day) 晚上，\($0)" } ?? "\(day) 晚上"
        }

        static func result(_ shown: NightReveal, homeAt: Int, livesHere: Bool) -> String {
            if shown.movedIn { return "第 \(shown.times) 次來，牠住下來了" }
            if livesHere { return "第 \(shown.times) 次來" }
            let left: String = Words.AquariumDex.untilHome(max(1, homeAt - shown.times))
            return shown.isNew ? "第一次來，\(left)" : "第 \(shown.times) 次來，\(left)"
        }

        static let newClue = "圖鑑多了一條線索"
        static func clue(_ fish: Fish, _ wish: FishWish) -> String {
            "\(Words.AquariumDex.name(fish))：\(self.wish(wish))"
        }

        static let next = "看下一晚"

        // 牠喜歡什麼。

        static let anyTank = "哪一缸都肯去"

        static func wish(_ wish: FishWish) -> String {
            switch wish {
            case .group(let name): return "只去\(name)的缸"
            case .special(.fixed): return "只去固定缸"
            case .special(.deep): return "只去儲蓄深海"
            case .waterAtLeast(let percent): return "水要剩 \(percent)% 以上"
            case .waterBelow(let percent): return "水剩不到 \(percent)% 才來"
            case .decor(let ids):
                let names: [String] = ids.compactMap { Decor.named($0) }.map { Words.AquariumShop.name($0) }
                return "旁邊要有" + names.joined(separator: "或")
            case .day(let number): return "\(number) 號以後才來"
            case .depth(let percent): return "儲蓄深海到過 \(percent)%"
            }
        }

        /// 還不知道的那一條，留空格。
        static func blank(_ wish: FishWish) -> String {
            switch wish {
            case .group, .special: return "只去\(gap)的缸"
            case .waterAtLeast, .waterBelow: return "水剩\(gap)才來"
            case .decor: return "旁邊要有\(gap)"
            case .day: return "\(gap)號以後才來"
            case .depth: return "儲蓄深海到過\(gap)"
            }
        }

        private static let gap = "＿＿＿"

        /// 空格給讀螢幕的人聽時念成「什麼」。
        static func spoken(_ line: String) -> String { line.replacingOccurrences(of: gap, with: "什麼") }
    }
}
