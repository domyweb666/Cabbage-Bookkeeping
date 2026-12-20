import FinanceCore

// 主畫面那一條小魚缸的字（多米 2026-12-20）。畫面上只有分類名，其他都是念給讀螢幕的人聽的。
// 「好擠」「滿出來了」跟水族館頁同一個說法。

extension Words {
    enum HomeTanks {
        /// 只訂了整個月的預算時，那一缸的名字。
        static let wholeMonth = "這個月"
        static let hint = "點兩下打開水族館"

        static let crowded = "好擠"
        static let over = "滿出來了"

        static func name(_ tank: TankStatus) -> String { tank.category?.name ?? wholeMonth }

        /// 整條念成一句：水族館。居住，花了預算的 100%，好擠。購物，花了預算的 40%。
        static func spoken(_ tanks: [TankStatus]) -> String {
            let parts = tanks.map { spoken($0) }
            return "水族館。" + parts.joined(separator: "。")
        }

        private static func spoken(_ tank: TankStatus) -> String {
            let base = "\(name(tank))，花了預算的 \(tank.fillPercent)%"
            switch tank.level {
            case .roomy: return base
            case .crowded: return "\(base)，\(crowded)"
            case .over: return "\(base)，\(over)"
            }
        }
    }
}
