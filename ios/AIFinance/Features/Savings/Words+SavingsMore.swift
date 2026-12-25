import FinanceCore

// 同時存好幾個、存到了送魚的字。只有一個目標時的字在 Words+Ledgers.swift（Words.Saving），
// 有數字的句子在 FinanceCore（SavingsText、SavingsBoardText）。
// 「存錢」「存到」照原本的說法，不叫目標、不叫達成。

extension Words {
    enum SavingMore {
        static let add = "再加一個"
        static let addHint = "同時存好幾筆錢，各有各的金額和日子。"
        /// 付費頁最上面那一句。
        static let needsFull = "同時存好幾筆錢要完整版。"
        /// 兩個以上時說明錢怎麼算。
        static let order = "存下來的錢先算給上面的，存滿了再算下一筆。"

        static func limit(_ count: Int) -> String { "最多同時存 \(count) 筆。" }

        // 存到了送魚的小卡
        static func giftTitle(_ fish: String) -> String { "\(fish)來了" }

        /// more 是這次另外還送了幾條。
        static func giftNote(more: Int) -> String {
            let also = more > 0 ? "另外還有 \(more) 條。" : ""
            return "存到了，這條送你。\(also)魚先收著，到水族館點魚缸就能放進去。"
        }
    }
}
