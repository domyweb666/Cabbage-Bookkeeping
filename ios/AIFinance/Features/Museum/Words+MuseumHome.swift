import FinanceCore

// 經營水族館在記帳這邊的字：記一筆那一行、今天卡、今天沒花錢、對帳和月結拿到的、改版說明（多米 2026-12-23）。
// 草稿 design/aquarium/museum-app/ 的 A、B、H、I。材料、缸、館的名字在 Words.Museum。
// 注意：在這個 extension 裡寫 Museum 指的是 Words.Museum。

extension Words {
    enum MuseumHome {
        // A 記一筆。

        /// 還沒選分類：「這筆拿得到 2 份材料」。選好的那一句在 Words.EntryMaterials。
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

        // B 今天卡。

        static func due(_ count: Int) -> String { "\(Money.grouped(count)) 張門票可以收" }
        /// 休館：沒有門票，也不扣任何東西。
        static let missed = "昨天沒記帳，休館一天。沒有扣任何東西。"

        // 今天沒花錢。

        static let noSpend = "今天沒花錢"
        static func noSpendSaved(_ gains: [MuseumGain]) -> String { "記好了，\(gained(gains))" }

        // H 對帳、月結拿到的。

        static func plus(_ count: Int) -> String { "+\(count)" }
        static func gainSpoken(_ label: String, _ count: Int) -> String {
            "\(label)\(Museum.material(nil)) \(count) 份"
        }
        static let freeNote = "布置缸的時候，當海藻、礁石、珊瑚、貝殼都行。"

        // 月結（草稿沒有，照原本的改）。

        static func monthReview(_ count: Int) -> String { "看看花了多少，拿 \(count) 份自選材料" }
        static let monthLines = "每一類花了多少"
        static let monthDone = "完成月結"
        static let monthResult = "月結好了"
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

        static let welcomeTitle = "水族館改版了"
        static let welcomeIntro = "記帳拿材料，修魚缸賣門票。"
        static func welcomeFish(_ count: Int) -> String { "\(count) 種魚都還在" }
        static let welcomeFishNote = "放進缸裡不用門票。"
        static func welcomePearls(_ pearls: Int, _ tickets: Int) -> String {
            "\(Money.grouped(pearls)) 顆珍珠換成 \(Money.grouped(tickets)) 張門票"
        }
        static func welcomeTickets(gift: Int, now: Int) -> String {
            "加上開館送的 \(gift) 張，現在有 \(Money.grouped(now)) 張。"
        }
        static let welcomeWater = "水位拿掉了"
        static let welcomeWaterNote = "還能花多少，看帳本最上面。"
        static let welcomeGo = "去看看"

        // 自己新增的分類。

        static let categoryGroup = "算在哪一類"
        static let categoryNone = "都不是"
        static let categoryNote = "記在這一類時，照選的那一類拿水族館的材料。都不是的話，拿自選材料。"
    }
}
