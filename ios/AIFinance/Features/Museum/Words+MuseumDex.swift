import FinanceCore

// 圖鑑的字（草稿 K，經營水族館的規則）。格數、票價、人氣都從 MuseumFish、MuseumParams 帶，不寫死。
// 口氣照原本的圖鑑：不用驚嘆號、不誇人、不催。

extension Words {
    enum MuseumDex {
        static let title = "圖鑑"

        /// 最上面：「見過 12／21 種」。
        static func total(_ met: Int) -> String { "看過 \(met)／\(MuseumFish.all.count) 種" }
        static let hint = "你有的魚、以前來過的魚，會有顏色。點一種魚，看牠喜歡哪種缸、去哪裡買。"

        // 格子上的小字。

        /// 「你有 2 條」
        static func own(_ count: Int) -> String { "你有 \(count) 條" }
        static let none = "還沒有"

        static let decorTitle = "裝飾"
        static let decorOwned = "你有"
        /// 「60 張門票」
        static func tickets(_ count: Int) -> String { "\(count) 張門票" }

        /// 一格給讀螢幕念的：「孔雀魚，你有 2 條」。
        static func spoken(_ name: String, _ note: String) -> String {
            note.isEmpty ? name : "\(name)，\(note)"
        }

        // 介紹卡。

        static let likes = "牠喜歡"
        /// 喜歡哪種缸：「海藻林」。沒有偏好的另外寫。
        static func home(_ kind: MuseumKind?) -> String {
            kind.map { Museum.tank($0) } ?? "沒有特別喜歡的缸，放哪裡都可以"
        }

        static func size(_ size: MuseumSize) -> String {
            switch size {
            case .small: "小魚"
            case .medium: "中魚"
            case .large: "大魚"
            }
        }

        /// 「大魚，占 3 格，人氣 9」
        static func room(_ fish: MuseumFish, params: MuseumParams = .standard) -> String {
            "\(size(fish.size))，要 \(fish.size.slots) 格，人氣 \(params.popularity(of: fish.size))"
        }

        /// 去哪裡買、幾張門票：「深海館開了就買得到，一條 300 張門票」。
        static func price(_ fish: MuseumFish, params: MuseumParams = .standard) -> String {
            let place: String
            switch fish.source {
            case .shop: place = "\(Museum.hall(0))就買得到"
            case .lastHall: place = "\(Museum.hall(params.halls.count - 1))開了就買得到"
            case .met: place = "遇到了就買得到"
            }
            return "\(place)，一條 \(tickets(params.tickets(for: fish.size)))"
        }

        /// 「1 條在缸裡，1 條收起來」。只有一種的就只寫那一種。
        static func whereabouts(inTanks: Int, stored: Int) -> String {
            var parts: [String] = []
            if inTanks > 0 { parts.append("\(inTanks) 條在缸裡") }
            if stored > 0 { parts.append("\(stored) 條收起來") }
            return parts.joined(separator: "，")
        }

        // 記帳小魚。

        static func littleHint(params: MuseumParams = .standard) -> String {
            "每一類花錢都有一種小魚。記過那一類，就會遇到牠。"
                + "遇到了可以買來放進缸裡，一條 \(tickets(params.tickets(for: .small)))。"
        }

        // 每一種魚的一句介紹。

        /// 圖鑑原本的介紹，講到水位、預算、存錢的那幾句換掉。記帳小魚沒有介紹，是空的。
        static func intro(_ fish: MuseumFish) -> String {
            if let line = intros[fish.id] { return line }
            return Fish.named(fish.id).map { AquariumDex.intro($0) } ?? ""
        }

        private static let intros: [String: String] = [
            "D01": "孔雀魚的尾巴比身體還大，游起來一直甩。",
            "D02": "小丑魚住在海葵裡。牠身上有一層黏黏的東西，不怕被海葵刺到。",
            "D05": "清潔蝦會爬到大魚身上，把牠們身上的小蟲吃掉。",
            "D08": "藍倒吊要很大的地方才游得開，晚上會躲進石縫裡睡。",
            "D12": "飛魚要先衝一段才飛得起來，可以貼著海面滑很遠。",
            "F01": "海葵選好地方就不太動，等吃的自己漂過來。",
            "F02": "寄居蟹長大了要換殼，看到空的會先鑽進去試試看。",
            "F03": "海星沒有頭，手斷了一隻還會再長回來。",
            "S02": "鮟鱇魚頭上掛著一根會發光的釣竿，小魚靠過來就被牠吃掉。",
            "S03": "皇帶魚比一台車還長，很少有人看過活的。",
            "V01": "河豚嚇到會把自己吹成一顆球，過一陣子才消。",
            "V03": "翻車魚喜歡浮在水面曬太陽，整條躺平。",
        ]
    }
}
