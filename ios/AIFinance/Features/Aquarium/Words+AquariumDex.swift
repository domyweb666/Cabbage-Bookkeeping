import FinanceCore
import Foundation

// 圖鑑、造景的字（白菜水族館，多米 2026-12-20；2026-12-22 改成晚上放飼料的玩法）。
// 魚和造景的名字、介紹用代號取；牠喜歡什麼的那幾句在 Words+AquariumNight.swift，數字照目錄表帶，不寫死。
// 口氣照成就：不用驚嘆號、不誇人、不催。
//
// 這個檔不取名 Words.Fish、Words.Decor：在 Words 裡面寫 Fish、Decor 要指得到 FinanceCore 的那兩個。
//
// 詞彙表（補）。文件定好的詞照用。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 全部魚的清單 | 圖鑑 | 收藏、魚冊 |
// | 還沒來過的魚留的空格，一晚補一條 | 線索 | 提示、情報 |
// | 用珍珠買的擺設 | 造景，放進缸裡 | 裝飾、道具、購買 |

extension Words {
    enum AquariumDex {
        static let title = "圖鑑"

        /// 最上面：「見過 5／21 種」。
        static func total(_ met: Int) -> String { "見過 \(met)／\(Fish.all.count) 種" }
        static func hint(homeAt: Int) -> String { "晚上放了飼料，隔天早上看誰來過。來 \(homeAt) 次就住下來。" }

        // 三區的標題、格子上的小字。

        static func tankTitle(_ tank: Fish.Tank) -> String {
            switch tank {
            case .daily: "日常缸"
            case .fixed: "固定缸"
            case .deep: "儲蓄深海"
            }
        }

        /// 每一區標題右邊：「見過 4／17」。
        static func metScore(_ met: Int, of total: Int) -> String { "看過 \(met)／\(total)" }

        static let livesHere = "住下來了"
        static let notMet = "還沒來過"

        /// 「來過 2 次」
        static func times(_ count: Int) -> String { "來過 \(count) 次" }
        /// 還沒來過、補了幾條線索：「線索 1／3」。
        static func clues(_ known: Int, of total: Int) -> String { "線索 \(known)／\(total)" }

        // 詳情。

        static let likes = "牠喜歡"
        static let cluesHint = "空格的地方，過一晚會補一條。"

        /// 「2026/11/25 第一次來」
        static func firstMet(_ day: String) -> String { slashed(day) + " 第一次來" }
        /// 「2026/11/26 住下來」
        static func settledOn(_ day: String) -> String { slashed(day) + " 住下來" }
        /// 「再來 3 次就住下來」
        static func untilHome(_ left: Int) -> String { "再來 \(left) 次就住下來" }

        private static func slashed(_ day: String) -> String {
            day.replacingOccurrences(of: "-", with: "/")
        }

        static func tankClosed(_ tank: SpecialTank) -> String {
            switch tank {
            case .fixed: "固定缸打開之後牠才會來"
            case .deep: "儲蓄深海打開之後牠才會來"
            }
        }

        /// 圖鑑一格給讀螢幕念的：「孔雀魚，來過 2 次」「海龜，還沒來過，線索 1／3」。
        static func spoken(_ fish: Fish, note: String, hasMet: Bool) -> String {
            var parts = [name(fish)]
            if !hasMet { parts.append(notMet) }
            if !note.isEmpty { parts.append(note) }
            return parts.joined(separator: "，")
        }

        // 每一條魚的名字、介紹。

        static func name(_ fish: Fish) -> String { entries[fish.id]?.name ?? fish.id }
        static func intro(_ fish: Fish) -> String { entries[fish.id]?.intro ?? "" }

        private static let entries: [String: (name: String, intro: String)] = [
            "D01": ("孔雀魚", "孔雀魚最好養，缸裡有一點水牠就過得很好。"),
            "D02": ("小丑魚", "小丑魚認得自己的家，吃飯錢還夠的時候常回來。"),
            "D03": ("蝴蝶魚", "蝴蝶魚愛漂亮，看到喜歡的東西會繞很多圈才走。"),
            "D04": ("海龜", "海龜游得慢，找到地方躲就趴著不動，可以睡一整晚。"),
            "D05": ("清潔蝦", "水淺的時候石縫露出來，清潔蝦就出來撿東西吃。"),
            "D06": ("鸚哥魚", "鸚哥魚整天啃珊瑚，晚上會吐一個泡泡把自己包起來睡。"),
            "D07": ("魟魚", "魟魚把自己埋在沙裡，只露出兩個眼睛看你。"),
            "D08": ("藍倒吊", "藍倒吊要很大的地方才游得開，水滿的時候才看得到。"),
            "D09": ("神仙魚", "神仙魚身體扁扁的，最喜歡從水草中間鑽過去。"),
            "D10": ("雀鯛", "雀鯛個子小脾氣大，誰靠近牠的地盤就追誰。"),
            "D11": ("獅子魚", "獅子魚把鰭整個張開慢慢晃過來，不太理人。"),
            "D12": ("飛魚", "飛魚要先衝一段才飛得起來，水太淺牠不來。"),
            "F01": ("海葵", "海葵選好地方就不太動，跟每個月的固定支出一樣。"),
            "F02": ("寄居蟹", "寄居蟹長大了要換殼，水淺的時候會出來找新的。"),
            "F03": ("海星", "水快退光的時候，海星才從石頭底下露出來。"),
            "S01": ("燈籠魚", "越往下越暗，燈籠魚自己帶著一盞小燈。"),
            "S02": ("鮟鱇魚", "鮟鱇魚頭上掛著一根釣竿，存錢存到一半才潛得到牠那裡。"),
            "S03": ("皇帶魚", "皇帶魚很少有人見過，存到訂的金額那天牠才會游上來。"),
            "V01": ("河豚", "河豚嚇到會把自己吹成一顆球，月底還有東西吃牠就放鬆了。"),
            "V02": ("海馬", "海馬游得很差，要用尾巴勾著東西才不會漂走。"),
            "V03": ("翻車魚", "翻車魚喜歡浮在水面曬太陽，月底水還很滿的缸才放得下牠。"),
        ]
    }

    /// 造景頁的字。
    enum AquariumShop {
        static let title = "裝飾"

        /// 「珍珠 35」
        static func pearls(_ count: Int) -> String { "珍珠 \(count)" }
        static let pearlsHint = "每週對帳、每月月結會拿到珍珠。有些魚看到喜歡的造景才會來。"

        /// 格子上的價錢：「15 顆」。
        static func price(_ cost: Int) -> String { "\(cost) 顆" }
        static let owned = "放進缸裡了"
        /// 點了但珍珠不夠，那一格改寫：「還差 5 顆」。
        static func shortTag(_ short: Int) -> String { "還差 \(short) 顆" }
        /// 同一件事給讀螢幕念的完整句：「水草，還差 5 顆珍珠」。
        static func shortSpoken(_ decor: Decor, short: Int) -> String { "\(name(decor))，還差 \(short) 顆珍珠" }

        /// 買之前問一次：「用 15 顆珍珠放一叢水草？」
        static func confirmTitle(_ decor: Decor) -> String {
            "用 \(decor.cost) 顆珍珠放\(entries[decor.id]?.measured ?? name(decor))？"
        }

        static let confirm = "放進缸裡"
        /// 選擺在哪一缸：「放進飲食缸」。
        static func put(in tank: TankStatus) -> String { "放進" + Words.Aquarium.tankName(tank) }
        /// 買過的那一格：「在飲食缸」。
        static func placed(in tank: TankStatus) -> String { "在" + Words.Aquarium.tankName(tank) }
        static func moveTitle(_ decor: Decor) -> String { "\(name(decor))要擺在哪一缸？" }
        static let saveFailed = "珍珠沒有少。手機空間可能不夠，清出空間後再按一次。"

        /// 造景頁一格給讀螢幕念的：「水草，15 顆」「水草，放進缸裡了」。
        static func spoken(_ decor: Decor, note: String) -> String { "\(name(decor))，\(note)" }

        static func name(_ decor: Decor) -> String {
            entries[decor.id]?.name ?? decor.id
        }

        /// measured：帶量詞的說法，確認那一句用。
        private static let entries: [String: (name: String, measured: String)] = [
            "G01": ("水草", "一叢水草"),
            "G02": ("石頭", "一顆石頭"),
            "G03": ("貝殼", "一個貝殼"),
            "G04": ("珊瑚", "一株珊瑚"),
            "G05": ("氣泡石", "一顆氣泡石"),
            "G06": ("海帶林", "一片海帶林"),
            "G07": ("沉船", "一艘沉船"),
            "G08": ("燈塔", "一座燈塔"),
        ]
    }
}
