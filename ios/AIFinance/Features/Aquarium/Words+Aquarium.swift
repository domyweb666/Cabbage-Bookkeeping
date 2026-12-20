import FinanceCore

// 白菜水族館的字（多米 2026-12-20）。第一段只有設定頁的開關、對帳結果上的珍珠那一列；
// 第二、三段的字（魚缸、飼料、圖鑑、調缸、月結、訪客）接著加在這個檔，或另外用 extension Words.Aquarium 拆。
//
// 詞彙表（補）。文件定好的詞照用，不另外取名字。
// | 東西 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 整個遊戲層 | 水族館 | 魚缸世界、養成 |
// | 對帳、月結拿到的 | 珍珠，幾顆 | 金幣、鑽石、點數 |
// | 記帳拿到的 | 飼料，幾份 | 食物、能量 |
// | 第一次看到一種魚 | 遇到 | 獲得、收集到 |

extension Words {
    enum Aquarium {
        static let title = "水族館"
        /// 設定頁「一般」那一區下面的一句：關掉會怎樣。
        static let settingsNote = "水族館關掉後，記帳、預算、分析都照舊。"
        static let pearls = "珍珠"

        /// 「+5」：這次拿到幾顆、幾份。
        static func gained(_ count: Int) -> String { "+\(count)" }
        /// 讀螢幕的人聽到的：「珍珠，加 5」。
        static func gainedSpoken(_ name: String, _ count: Int) -> String { "\(name)，加 \(count)" }
    }
}
