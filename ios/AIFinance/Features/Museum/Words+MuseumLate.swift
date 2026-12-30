import FinanceCore

// 後面四樣設施（飼料間、導覽板、繁殖室、表演池）的字，和設施視窗裡「全館的設施」那一區、設施詳情視窗共用的幾句。
// 照 docs/經營成本與設施-規劃-2026-12-30.md 第四段：花的叫門票、單位是張；等級寫「幾級」；材料的單位是份。
// 不說負債、欠、還。數字一律從規則來，這裡不寫死。名字和「現在／升到幾級」那幾句在 Words.Costs。
extension Words {
    enum Late {
        // MARK: 設施視窗裡那一區

        static let cardTitle = "全館的設施"
        static let cardNote = "全館各一座。蓋和升級要門票和材料，材料哪一種都可以。"

        /// 「開到第 3 館才能蓋」
        static func fromHall(_ number: Int) -> String { "開到第 \(number) 館才能蓋" }

        /// 飼料間：「修好 3 個缸才能蓋」
        static func fromTanks(_ need: Int) -> String { "修好 \(need) 個缸才能蓋" }

        static let canBuild = "可以蓋了"
        static let canUpgrade = "可以升級"

        /// 清單那一列念出來的。
        static func rowSpoken(_ facility: MuseumFacility, status: String, detail: String) -> String {
            "\(Costs.facility(facility))，\(status)，\(detail)"
        }

        // MARK: 設施的視窗

        /// 「開到第 3 館才能蓋。現在開到第 2 館。」
        static func lockedHalls(need: Int, have: Int) -> String {
            "\(fromHall(need))。現在開到第 \(have) 館。"
        }

        /// 「先修好 3 個缸才能蓋。現在修好 2 個。」
        static func lockedTanks(need: Int, have: Int) -> String {
            "先修好 \(need) 個缸才能蓋。現在修好 \(have) 個。"
        }

        static func buildTitle(_ facility: MuseumFacility) -> String { "蓋\(Costs.facility(facility))" }

        // MARK: 飼料間

        /// 「飼料現在 15 張，升級後 12 張。」還沒蓋是「蓋好後」。
        static func feedChange(now: Int, after: Int, isBuilding: Bool) -> String {
            "飼料現在 \(Money.grouped(now)) 張，\(isBuilding ? "蓋好後" : "升級後") \(Money.grouped(after)) 張。"
        }

        /// 有飼育員的時候才寫：「飼育員先省，剩下的飼料間再省，現在飼料一共少 44%。」
        static func withKeeper(_ percent: Int) -> String {
            "飼育員先省，剩下的飼料間再省，現在飼料一共少 \(percent)%。"
        }

        // MARK: 導覽板

        static let boardNote = "要有缸對上今天的客人才有用：招牌缸，或導覽員帶去的缸。"

        /// 「照今天的客人，導覽板多賣 6 張。」
        static func boardToday(_ tickets: Int) -> String { "照今天的客人，導覽板多賣 \(Money.grouped(tickets)) 張。" }
        static let boardNone = "今天沒有缸對上客人，導覽板沒有多賣。"

        /// 今天的門票那張單子下面：「門票那一行裡有 6 張是導覽板多賣的。」
        static func billBoard(_ tickets: Int) -> String { "門票那一行裡有 \(Money.grouped(tickets)) 張是導覽板多賣的。" }

        // MARK: 繁殖室

        static let babiesTitle = "小魚"

        /// 「有 2 隻在等，最多留 3 隻。」
        static func waiting(_ count: Int, room: Int) -> String { "有 \(count) 隻在等，最多留 \(room) 隻。" }
        static let noneWaiting = "現在沒有小魚在等。"

        /// 「再開館 2 天生下一隻。」
        static func nextBaby(_ days: Int) -> String { "再開館 \(days) 天生下一隻。" }
        static let nurseryFull = "滿了，接走一隻才會再生。"
        static let babySoon = "下一個開館的日子就生。"
        static let babiesNote = "等著的小魚不吃飼料。放進缸、收起來都不用門票。"

        static let place = "放進缸"
        static let store = "收起來"
        static let pickTank = "放進哪一缸？"
        static let noRoom = "現在沒有缸放得下，可以先收起來。"

        /// 「淺海館 2 號缸」
        static func tankTitle(hall: Int, number: Int) -> String { "\(Museum.hall(hall)) \(number) 號缸" }

        /// 「海藻林，還放得下 2 個」
        static func tankDetail(_ kind: MuseumKind, room: Int) -> String { "\(Museum.tank(kind))，還放得下 \(room) 個" }

        static func placeSpoken(_ fish: String) -> String { "把\(fish)\(place)" }
        static func storeSpoken(_ fish: String) -> String { "把\(fish)\(store)" }

        /// 「小丑魚放進淺海館的海藻林了」
        static func placed(_ fish: String, hall: Int, kind: MuseumKind) -> String {
            "\(fish)放進\(Museum.hall(hall))的\(Museum.tank(kind))了"
        }

        static func stored(_ fish: String) -> String { "\(fish)收起來了" }

        /// 換日後那一句：「繁殖室生了一隻小丑魚」
        static func born(_ fish: String) -> String { "繁殖室生了一隻\(fish)" }

        /// 立體畫面標籤後半：「繁殖室　3 隻」
        static func tagBabies(_ count: Int) -> String { "\(count) 隻" }

        // MARK: 表演池

        static let showTitle = "特展"
        static let showDay = "特展日"
        static let showRule = "每週第一個開館的日子是特展日，一週一場。"

        /// 「今天是特展日，門票多賣 50%，大約多 60 張。」
        static func showToday(percent: Int, tickets: Int) -> String {
            let first = "今天是\(showDay)，門票多賣 \(percent)%"
            return tickets > 0 ? first + "，大約多 \(Money.grouped(tickets)) 張。" : first + "。"
        }

        static let showIfOpen = "這週還沒辦特展。今天記一筆開館，今天就是特展日。"

        /// 「這週的特展辦過了。下一場在下週第一個開館的日子，最快是 1 月 4 日。」next 是 yyyy-MM-dd。
        static func showDone(next: String) -> String {
            let parts = next.split(separator: "-").compactMap { Int($0) }
            let first = "這週的特展辦過了。下一場在下週第一個開館的日子"
            return parts.count == 3 ? first + "，最快是 \(parts[1]) 月 \(parts[2]) 日。" : first + "。"
        }

        /// 今天的門票那張單子多的一行。
        static let billShow = "特展多賣的"

        // MARK: 立體畫面的標籤

        static func tagSpoken(_ facility: MuseumFacility, status: String, extra: String?) -> String {
            let first = "\(Costs.facility(facility))，\(status)"
            return extra.map { first + "，" + $0 } ?? first
        }

        // MARK: 設施視窗右邊那顆

        /// 館上面那一條旁邊的小圓鈕：開整個設施視窗。
        static let all = "全部設施"
    }
}
