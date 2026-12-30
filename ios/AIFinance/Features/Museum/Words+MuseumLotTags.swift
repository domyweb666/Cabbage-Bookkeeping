import FinanceCore

// 立體畫面上空地那一顆標籤的字。店名、「沒貨」用 Words.Lots 的，這裡只放標籤自己的。

extension Words {
    enum LotTags {
        /// 能蓋、還沒蓋。
        static let empty = "空地"

        /// 「紀念品店」，沒貨是「紀念品店　沒貨」的後半。
        static var out: String { Lots.noStock }

        // MARK: 讀螢幕

        static var spokenCanBuild: String { "\(empty)，可以蓋了" }
        static var spokenEmpty: String { "\(empty)，還沒蓋" }

        /// 「紀念品店 2 級」「紀念品店 2 級，沒貨」
        static func spoken(_ kind: MuseumLotKind, level: Int, isOut: Bool) -> String {
            let name = Lots.nameLevel(kind, level: level)
            return isOut ? "\(name)，\(out)" : name
        }
    }
}
