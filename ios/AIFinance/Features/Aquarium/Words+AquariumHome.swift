import FinanceCore

// 主畫面那一條小魚缸的字（多米 2026-12-20）。畫面上只有分類名，其他都是念給讀螢幕的人聽的。
// 「水淺了」「退潮了」跟水族館頁同一個說法。
// 2026-12-23 換成 3D 轉盤（HomeTankRing），魚缸下面多一行「還能花」，字也在這裡。

extension Words {
    enum HomeTanks {
        /// 只訂了整個月的預算時，那一缸的名字。
        static let wholeMonth = "這個月"
        static let hint = "點兩下打開水族館"

        static let crowded = "水淺了"
        static let over = "退潮了"

        static func name(_ tank: TankStatus) -> String { tank.category?.name ?? wholeMonth }

        /// 魚缸下面那一行的前半：「飲食還能花」；花超過了寫「飲食 超出」。後半是數字。
        static func leftLabel(_ tank: TankStatus, isOver: Bool) -> String {
            isOver ? "\(name(tank)) \(Words.Aquarium.insideOver)" : "\(name(tank))\(Words.Aquarium.insideLeft)"
        }

        /// 讀屏換缸的動作。
        static let nextTank = "下一缸"
        static let previousTank = "上一缸"

        /// 整條念成一句：水族館。居住，預算剩 0%，水淺了。購物，預算剩 60%。
        static func spoken(_ tanks: [TankStatus], hasGuest: Bool) -> String {
            let parts = tanks.map { spoken($0) }
            let news = hasGuest ? Words.NightFeed.someoneCame + "。" : ""
            return "水族館。" + news + parts.joined(separator: "。")
        }

        private static func spoken(_ tank: TankStatus) -> String {
            let base = "\(name(tank))，預算剩 \(tank.waterPercent)%"
            switch tank.level {
            case .roomy: return base
            case .crowded: return "\(base)，\(crowded)"
            case .over: return "\(base)，\(over)"
            }
        }
    }
}
