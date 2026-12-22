import FinanceCore

// 記帳小魚的字（多米 2026-12-22：每個內建支出分類一種小魚，共 67 種）。
// 魚名照 design/aquarium/small_fish_species.json，編號是分類編號（TxCategory.number）；那邊改了這裡要跟著改。
// 圖在 Assets：Fish-Small-編號（側面）、FishSheet-Small-編號（轉身圖）。
// 口氣照圖鑑：不用驚嘆號、不誇人、不催。
//
// 詞彙表（補）。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 每記一筆支出缸裡多的那一條 | 記帳小魚 | 小魚苗、魚寶寶 |
// | 第一次記某個分類、看到那一種小魚 | 遇到 | 解鎖、獲得、收集到 |
// | 同一類記得多，那一種魚變大 | 長大（小、中、大） | 升級、進化、等級 |
// | 偶爾出現、顏色不一樣的那一條 | 稀有色 | 閃光、異色、SSR |

extension Words {
    enum SmallFish {
        /// 圖鑑那一區的標題。
        static let title = "記帳小魚"
        static let hint = "每個支出分類有一種小魚，記過那一類就會遇到。同一類記得越多，魚越大。"

        /// 一共幾種。
        static var total: Int { names.count }

        /// 這個分類編號的小魚叫什麼。不是內建支出分類的編號回 nil。
        static func name(number: Int) -> String? {
            names[number]
        }

        /// 標題右邊：「遇到 6／67」。
        static func score(_ met: Int) -> String { AquariumDex.metScore(met, of: total) }

        /// 每一組標題右邊：「2／11」。
        static func groupScore(_ met: Int, of count: Int) -> String { "\(met)／\(count)" }

        // 圖鑑的格子。

        /// 還沒遇到的那一格，魚名的位置寫這個。
        static let unknown = "？"

        /// 還沒遇到的那一格下面的小字：「記一筆宵夜」。
        static func howTo(_ category: String) -> String { "記一筆\(category)" }

        /// 遇到的一格給讀螢幕念的：「金魚，遇到了，飲食，中，再 12 筆長大」；遇過稀有色再多一句。
        static func spokenMet(_ fish: String, category: String, count: Int, hasRare: Bool) -> String {
            var parts: [String] = [fish, AquariumDex.metTag, category, sizeName(count), growth(count)]
            if hasRare { parts.append(rareMetTag) }
            return parts.joined(separator: "，")
        }

        /// 還沒遇到的一格給讀螢幕念的：「還沒遇到，記一筆宵夜會遇到」。
        static func spokenUnmet(category: String) -> String {
            "\(AquariumDex.notMet)，\(howTo(category))會遇到"
        }

        // 第一次記某個分類時跳的小卡。

        /// 「遇到鬥魚」
        static func metTitle(_ fish: String) -> String { "遇到\(fish)" }

        /// 「第一次記娛樂」
        static func firstTime(_ category: String) -> String { "第一次記\(category)" }

        // 長大（同一類累積記了幾筆，門檻在 SmallFishRules）。

        /// 現在多大：「小」「中」「大」。
        static func sizeName(_ count: Int) -> String {
            switch SmallFishRules.size(count: count) {
            case .small: return "小"
            case .medium: return "中"
            case .large: return "大"
            }
        }

        /// 離下一階還差幾筆：「再 12 筆長大」；最大的寫「長到最大了」。
        static func growth(_ count: Int) -> String {
            guard let more = SmallFishRules.toNext(count: count) else { return "長到最大了" }
            return "再 \(more) 筆長大"
        }

        /// 缸內頁資訊卡上的那一行：「中．再 12 筆長大」。
        static func sizeLine(_ count: Int) -> String { "\(sizeName(count))．\(growth(count))" }

        // 稀有色（每一筆有二十分之一的機會，機率在 SmallFishRules）。

        /// 資訊卡、小卡上的小標。
        static let rareTag = "稀有色"

        /// 圖鑑的格子給讀螢幕念的那一句。
        static let rareMetTag = "遇過稀有色"

        /// 那一區標題右邊第二行：「稀有色 1／67」。
        static func rareScore(_ met: Int) -> String { "\(rareTag) \(met)／\(total)" }

        /// 「遇到稀有色的斑馬鰍」
        static func rareMetTitle(_ fish: String) -> String { "遇到\(rareTag)的\(fish)" }

        /// 小卡上的小字：「記日用時，大約每 20 條有一條是這個顏色」
        static func rareNote(_ category: String) -> String {
            "記\(category)時，大約每 \(SmallFishRules.rareOneIn) 條有一條是這個顏色"
        }

        /// 分類編號 → 魚名。
        private static let names: [Int: String] = [
            1: "金魚", 2: "劍尾魚", 3: "人字蝶", 4: "斑馬鰍", 5: "鼠魚",
            6: "鬥魚", 7: "清潔魚", 8: "角蝶魚", 9: "霓虹燈魚", 10: "旗魚",
            11: "接吻魚", 12: "銀板魚",
            101: "蛋黃魚", 102: "獅頭魚", 103: "琉金", 104: "出目金", 105: "珍珠魚",
            106: "茶金", 107: "水泡眼", 108: "蘿蔔金魚", 109: "三色金魚", 110: "土佐金",
            111: "黑瑪麗", 112: "藍眼燈", 113: "鯖魚", 114: "小黃魚", 115: "秋刀魚",
            116: "藍翼魚", 117: "鐵甲魚", 118: "黃金鼠魚", 119: "玻璃貓", 120: "電鰻",
            121: "紅尾鯰", 122: "網紋鼠", 123: "熊貓鼠", 124: "琵琶鼠", 125: "土虱",
            126: "白鼠魚", 127: "老虎鯰", 128: "黃火箭", 129: "咖啡蝶", 130: "胭脂蝶",
            131: "藍線蝶", 132: "月光魚", 133: "黑禮服", 134: "馬賽克魚", 135: "琴尾魚",
            136: "藍曼龍", 137: "彩虹魚", 138: "雙色龍", 139: "青衣魚", 140: "鳳頭魚",
            141: "蘇眉魚", 142: "血鸚鵡", 143: "金波羅", 144: "狗頭魚", 145: "氣球魚",
            146: "愛心魚", 147: "燕魚", 148: "黑天使", 149: "金鼓魚", 150: "皇后仙",
            151: "月亮魚", 152: "白鯧", 153: "金鯧", 154: "食人魚", 155: "虎皮魚",
        ]
    }
}
