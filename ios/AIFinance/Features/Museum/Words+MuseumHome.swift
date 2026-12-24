import FinanceCore

// 經營水族館在記帳這邊的字：記一筆那一行、主畫面卡片、今天沒花錢、對帳和月結拿到的、改版說明（多米 2026-12-23）。
// 草稿 design/aquarium/museum-app/ 的 A、B、H、I。材料、缸、館的名字在 Words.Museum。
// 注意：在這個 extension 裡寫 Museum 指的是 Words.Museum。

extension Words {
    enum MuseumHome {
        // A 記一筆。

        /// 選好分類：「記下就拿 2 份海藻」。
        static func entry(_ count: Int, _ kind: MuseumKind?) -> String {
            "記下就拿 \(count) 份\(Museum.material(kind))"
        }
        /// 還沒選分類：「這筆拿得到 2 份材料」。
        static func entry(_ count: Int) -> String { "這筆拿得到 \(count) 份材料" }

        /// 分類格給讀螢幕念的：「飲食，拿海藻」。
        static func categorySpoken(_ name: String, _ kind: MuseumKind) -> String {
            "\(name)，拿\(Museum.material(kind))"
        }

        /// 「記好了。飲食 NT$120，海藻 +2」
        static func saved(_ category: TxCategory, _ amount: Int, _ gains: [MuseumGain]) -> String {
            "記好了。\(category.name) \(Money.format(amount))，\(gained(gains))"
        }

        /// 「海藻 +2」。補發時可能有好幾種，同一種加在一起。
        static func gained(_ gains: [MuseumGain]) -> String {
            var kinds: [MuseumKind?] = []
            for gain in gains where !kinds.contains(gain.kind) { kinds.append(gain.kind) }
            return kinds.map { kind in
                let count = gains.reduce(0) { $0 + ($1.kind == kind ? $1.count : 0) }
                return "\(Museum.material(kind)) +\(count)"
            }
            .joined(separator: "、")
        }

        // B 主畫面卡片。

        static let title = "水族館"
        static let hint = "點兩下進水族館"

        static func due(_ count: Int) -> String { "\(Money.grouped(count)) 張門票可以收" }
        static func tomorrow(_ count: Int) -> String { "明天有 \(Money.grouped(count)) 張門票" }
        static let missed = "昨天沒記帳，沒有門票"
        static let collected = "今天的門票收好了"
        static let recordFirst = "記一筆，明天就有門票"

        static func tankNeedsMaterials(_ short: Int) -> String { "再 \(short) 份材料就能蓋一缸" }
        static func tankNeedsTickets(_ short: Int) -> String { "蓋缸還差 \(Money.grouped(short)) 張門票" }
        static let canBuild = "材料夠蓋一缸了"
        static let allOpen = "五個館都開了"
        static func canOpen(_ hall: Int) -> String { "可以開\(Museum.hall(hall))了" }
        static func hallNeedsMaterials(_ hall: Int, _ short: Int) -> String {
            "開\(Museum.hall(hall))還差 \(short) 份材料"
        }
        static func hallNeedsTickets(_ hall: Int, _ short: Int) -> String {
            "開\(Museum.hall(hall))還差 \(Money.grouped(short)) 張門票"
        }

        /// 選單「水族館」右邊的小字。
        static func menuTickets(_ count: Int) -> String { "\(Money.grouped(count)) 張門票" }

        // 今天沒花錢。

        static let noSpend = "今天沒花錢"
        static func noSpendNote(_ count: Int) -> String { "拿 \(count) 份萬用材料" }
        static let noSpendDone = "記好了"
        static let noSpendButton = "記下"
        static func noSpendSaved(_ gains: [MuseumGain]) -> String { "記好了，\(gained(gains))" }

        // H 對帳、月結拿到的。

        static func plus(_ count: Int) -> String { "+\(count)" }
        static func gainSpoken(_ label: String, _ count: Int) -> String {
            "\(label)\(Museum.material(nil)) \(count) 份"
        }
        static let freeNote = "蓋缸的時候，可以當成海藻、礁石、珊瑚或貝殼。"

        // 月結（草稿沒有，照原本的改）。

        static func monthReview(_ count: Int) -> String { "看看花了多少，拿 \(count) 份萬用材料" }
        static let monthLines = "每一類花了多少"
        static let monthDone = "看完了"
        static let monthResult = "看完了"
        static func monthLedger(_ name: String) -> String { "這是「\(name)」的。" }
        static func monthLine(_ tank: TankStatus) -> String { tank.category?.name ?? "整個月" }
        /// 「飲食，花了 NT$5,520，預算 NT$6,000，沒有花超過，還剩 480」
        static func monthLineSpoken(_ tank: TankStatus) -> String {
            var parts = [monthLine(tank), "花了 \(Money.format(tank.spent))"]
            if tank.hasBudget { parts.append("預算 \(Money.format(tank.budget))") }
            parts.append(AquariumMonth.result(tank))
            return parts.joined(separator: "，")
        }

        // I 更新後第一次打開。

        static let welcomeTitle = "水族館變新了"
        static let welcomeIntro = "記帳拿材料，蓋魚缸賣門票。"
        static func welcomeFish(_ count: Int) -> String { "\(count) 種魚都還在" }
        static let welcomeFishNote = "放進缸裡不用門票。"
        static func welcomePearls(_ pearls: Int, _ tickets: Int) -> String {
            "\(Money.grouped(pearls)) 顆珍珠換成 \(Money.grouped(tickets)) 張門票"
        }
        static func welcomeTickets(gift: Int, now: Int) -> String {
            "加上開館送的 \(gift) 張，現在有 \(Money.grouped(now)) 張。"
        }
        static let welcomeWater = "水不會變少了"
        static let welcomeWaterNote = "還能花多少，看「紀錄」最上面。"
        static let welcomeGo = "去看看"

        // 自己新增的分類。

        static let categoryGroup = "算在哪一類"
        static let categoryNone = "都不是"
        static let categoryNote = "記這一類的時候，會拿到那一種水族館材料。都不是的話，拿萬用材料。"
    }
}
