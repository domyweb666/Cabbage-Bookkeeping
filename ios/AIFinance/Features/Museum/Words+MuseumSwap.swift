import FinanceCore

// 換材料的字（2026-12-27 接手水族館）。照試玩版 design/takeover-proto-1227。
// 材料的名字在 Words.Museum。幾份換一份從規則來，這裡不寫死。

extension Words {
    enum MuseumSwap {
        static let title = "換材料"

        /// 「3 份同一種，換 1 份自選材料。自選材料修哪一種缸都能用。」
        static var note: String {
            let free = Museum.material(nil)
            return "\(MuseumParams.standard.swap) 份同一種，換 1 份\(free)。\(free)修哪一種缸都能用。"
        }

        /// 「你有 6 份」
        static func held(_ count: Int) -> String { "你有 \(Money.grouped(count)) 份" }
        static let go = "換 1 份"

        /// 按鈕給讀螢幕念的：「拿 3 份海藻換 1 份自選材料」。
        static func spokenGo(_ kind: MuseumKind) -> String {
            "拿 \(MuseumParams.standard.swap) 份\(Museum.material(kind))換 1 份\(Museum.material(nil))"
        }

        /// 「自選材料現在有 2 份。」
        static func freeNow(_ count: Int) -> String {
            "\(Museum.material(nil))現在有 \(Money.grouped(count)) 份。"
        }

        static var swapped: String { "換好了，\(Museum.material(nil)) +1" }
        static let done = "好了"

        /// 資源列上的材料給讀螢幕念的提示：點了打開換材料。
        static let hint = "打開換材料"
    }
}
