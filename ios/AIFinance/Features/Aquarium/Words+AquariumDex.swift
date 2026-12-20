import FinanceCore

// 圖鑑、孵化、造景的字（白菜水族館第二段，多米 2026-12-20）。
// 魚和造景的名字、條件、介紹用代號取；定義、門檻、價錢在 FinanceCore/AquariumCatalog.swift。
// 條件那一句裡的數字（7 天、4 次、25%）是照目錄表寫的，那邊改了門檻這裡要跟著改。
// 口氣照成就：不用驚嘆號、不誇人、不催。條件全部明寫，沒有秘密的魚。
//
// 這個檔不取名 Words.Fish、Words.Decor：在 Words 裡面寫 Fish、Decor 要指得到 FinanceCore 的那兩個。
//
// 詞彙表（補）。文件定好的詞照用。
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 全部魚的清單 | 圖鑑 | 收藏、魚冊 |
// | 條件做到、第一次看到一種魚 | 遇到 | 解鎖、獲得、收集到 |
// | 用飼料讓遇到的魚進缸 | 孵化、孵出來 | 兌換、召喚 |
// | 用珍珠買的擺設 | 造景，放進缸裡 | 裝飾、道具、購買 |
// | 留下來的訪客清單 | 訪客簿 | 來賓、紀念冊 |

extension Words {
    enum AquariumDex {
        static let title = "圖鑑"

        // 最上面：手上的飼料。

        /// 「飼料 12」
        static func feed(_ count: Int) -> String { "飼料 \(count)" }
        static func feedHint(_ perDay: Int) -> String { "有記帳的那天會拿到 \(perDay) 份。" }

        // 三區的標題、格子上的小字。

        static func tankTitle(_ tank: Fish.Tank) -> String {
            switch tank {
            case .daily: "日常缸"
            case .fixed: "固定缸"
            case .deep: "儲蓄深海"
            }
        }

        /// 每一區標題右邊：「遇到 4／12」。
        static func metScore(_ met: Int, of total: Int) -> String { "遇到 \(met)／\(total)" }

        /// 格子上還沒遇到的累積型：「3／7」。
        static func score(_ value: Int, of goal: Int) -> String { "\(value)／\(goal)" }

        static let canHatchTag = "可以孵化"
        static let metTag = "遇到了"
        static let hatchedTag = "孵出來了"
        static let notMet = "還沒遇到"

        // 詳情。

        /// 條件那張卡的小標：還沒遇到、遇到之後。
        static let howToMeet = "怎麼遇到牠"
        static let howMet = "你是怎麼遇到牠的"

        /// 「2026/11/25 遇到」
        static func metOn(_ day: String) -> String { slashed(day) + " 遇到" }
        /// 「2026/11/26 孵出來」
        static func hatchedOn(_ day: String) -> String { slashed(day) + " 孵出來" }

        private static func slashed(_ day: String) -> String {
            day.replacingOccurrences(of: "-", with: "/")
        }

        /// 詳情上累積型還沒遇到時寫數到哪：「3／7 天」；深海的是「0%／25%」。
        static func count(_ value: Int, of fish: Fish) -> String {
            let unit = entries[fish.id]?.unit ?? ""
            if unit == percent { return "\(value)\(percent)／\(fish.goal)\(percent)" }
            return "\(value)／\(fish.goal) \(unit)"
        }

        static func hatch(_ cost: Int) -> String { "用 \(cost) 份飼料孵化" }
        static func feedShort(_ short: Int) -> String { "還差 \(short) 份飼料" }

        static func tankClosed(_ tank: SpecialTank) -> String {
            switch tank {
            case .fixed: "固定缸打開之後才能孵"
            case .deep: "儲蓄深海打開之後才能孵"
            }
        }

        /// 孵出來之後：「在日常缸裡游」。
        static func swimming(_ tank: Fish.Tank) -> String { "在\(tankTitle(tank))裡游" }

        /// 詳情最下面、按鈕上面那一句：現在為什麼不能孵，或牠現在在哪。能孵的時候不用寫，按鈕自己會講。
        static func status(_ problem: HatchProblem?, fish: Fish) -> String? {
            guard let problem else { return nil }
            switch problem {
            case .alreadyHatched: return swimming(fish.tank)
            case .notMet: return notMet
            case .tankClosed(let tank): return tankClosed(tank)
            case .notEnoughFeed(let short): return feedShort(short)
            }
        }

        /// 孵出來那一下給讀螢幕念的：「孔雀魚，孵出來了」。
        static func hatchedSpoken(_ fish: Fish) -> String { "\(name(fish))，\(hatchedTag)" }

        static let saveFailed = "飼料沒有少。手機空間可能不夠，清出空間後再按一次。"

        /// 圖鑑一格給讀螢幕念的：「孔雀魚，遇到了，可以孵化」「小丑魚，還沒遇到，有記帳的日子累計 7 天。3／7 天」。
        static func spoken(_ fish: Fish, isMet: Bool, isHatched: Bool, canHatch: Bool, progress: Int) -> String {
            var parts = [name(fish)]
            if isHatched {
                parts.append(hatchedTag)
            } else if isMet {
                parts.append(metTag)
                if canHatch { parts.append(canHatchTag) }
            } else {
                // 條件那一句自己有句號，數到哪直接接在後面。
                let counted = fish.isCumulative ? count(progress, of: fish) : ""
                parts += [notMet, condition(fish) + counted]
            }
            return parts.joined(separator: "，")
        }

        // 最下面的訪客簿（第三段會把留下來的訪客列在這裡）。

        static let visitorTitle = "訪客簿"
        static let visitorHint = "每個月會有一位訪客，留下來的會記在這裡。"

        // MARK: - 每一條魚的名字、條件、介紹

        static func name(_ fish: Fish) -> String {
            entries[fish.id]?.name ?? fish.id
        }

        /// 做到什麼會遇到。
        static func condition(_ fish: Fish) -> String {
            entries[fish.id]?.condition ?? ""
        }

        /// 一句介紹：牠跟這個理財動作有什麼關係。
        static func intro(_ fish: Fish) -> String {
            entries[fish.id]?.intro ?? ""
        }

        private static let percent = "%"

        private struct FishText {
            let name: String
            let condition: String
            let intro: String
            /// 累積型寫進度用的單位。做一次就算的那幾條用不到，留空。
            let unit: String

            init(_ name: String, _ condition: String, _ intro: String, _ unit: String) {
                self.name = name
                self.condition = condition
                self.intro = intro
                self.unit = unit
            }
        }

        private static let entries: [String: FishText] = [
            "D01": FishText(
                "孔雀魚", "記下第一筆。",
                "孔雀魚最好養，很多人的第一缸從牠開始，就像記帳從第一筆開始。", ""
            ),
            "D02": FishText(
                "小丑魚", "有記帳的日子累計 7 天。",
                "小丑魚認得自己的家，常回來記帳的人牠也認得。", "天"
            ),
            "D03": FishText(
                "蝴蝶魚", "有記帳的日子累計 30 天。",
                "蝴蝶魚要水質穩定才肯住下來，記了 30 天的缸夠穩了。", "天"
            ),
            "D04": FishText(
                "海龜", "有記帳的日子累計 100 天。",
                "海龜游得慢卻游得遠，100 天也是一天一天記出來的。", "天"
            ),
            "D05": FishText(
                "清潔蝦", "第一次對帳。",
                "清潔蝦幫別的魚清掉身上的髒東西，對帳清的是帳上漏記的。", ""
            ),
            "D06": FishText(
                "鸚哥魚", "對帳 4 次。",
                "鸚哥魚一口一口啃出整片白沙，對帳也是一次一次對出來的。", "次"
            ),
            "D07": FishText(
                "魟魚", "對帳 12 次。",
                "魟魚貼著海底游，底下有什麼牠最清楚，常對帳的人也最清楚自己的錢。", "次"
            ),
            "D08": FishText(
                "藍倒吊", "有一個過完的月份對帳 2 次以上，日常缸一缸都沒滿出來。",
                "藍倒吊喜歡寬一點的地方游，每一缸都沒滿出來的月份牠才住得慣。", ""
            ),
            "D09": FishText(
                "神仙魚", "同一個月裡調缸 3 次。",
                "神仙魚對住的地方很挑，肯花時間調缸的人才留得住牠。", "次"
            ),
            "D10": FishText(
                "雀鯛", "月結 1 次。",
                "雀鯛每天巡自己那一小塊地盤，月結就是把過完的那個月巡一遍。", ""
            ),
            "D11": FishText(
                "獅子魚", "月結 3 次。",
                "獅子魚把鰭整個張開才好看，三個月的帳攤開來看也是。", "次"
            ),
            "D12": FishText(
                "飛魚", "回頭補記過 3 筆以前的帳。",
                "飛魚跳出水面還是會落回來，漏掉的帳回頭補上一樣算數。", "筆"
            ),
            "F01": FishText(
                "海葵", "設了第一項固定支出。",
                "固定支出就像海葵，待在原地不會動。", ""
            ),
            "F02": FishText(
                "寄居蟹", "停掉一項固定支出。剛設好就刪的不算。",
                "寄居蟹殼不合身就換一個，用不到的固定支出也可以停掉。", ""
            ),
            "F03": FishText(
                "海星",
                "有一個月固定支出佔收入的比例比前一個月低。兩個月都要記收入、都要對帳 2 次以上。",
                "海星少了一隻腳會慢慢長回來，固定支出少一點，手邊的錢也會慢慢多回來。", ""
            ),
            "S01": FishText(
                "燈籠魚", "儲蓄深海到過 25%。",
                "越往下越暗，燈籠魚自己帶著一盞小燈，存到四分之一就看得到牠。", percent
            ),
            "S02": FishText(
                "鮟鱇魚", "儲蓄深海到過 50%。",
                "鮟鱇魚住在很深的地方，存錢存到一半才潛得到那裡。", percent
            ),
            "S03": FishText(
                "皇帶魚", "儲蓄深海到過 100%。",
                "皇帶魚很少有人見過，存到訂的金額那天牠才會游上來。", percent
            ),
        ]
    }

    /// 造景頁的字。
    enum AquariumShop {
        static let title = "造景"

        /// 「珍珠 35」
        static func pearls(_ count: Int) -> String { "珍珠 \(count)" }
        static let pearlsHint = "每週對帳、每月月結會拿到珍珠。"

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
