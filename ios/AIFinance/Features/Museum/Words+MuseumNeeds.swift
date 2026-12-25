import FinanceCore

// 花東西之前要說清楚的字：還差幾份、去哪裡拿、這次付什麼、要不要拿別的補；換招牌；收藏的兩格（多米 2026-12-25）。
// 材料、缸、館、客人的名字在 Words.Museum。數字一律從規則來，這裡不寫死。

extension Words {
    enum MuseumNeeds {
        // MARK: 去哪裡拿

        /// 記哪一類的帳會拿到這種材料。
        private static func record(_ kind: MuseumKind) -> String {
            switch kind {
            case .food: "記吃喝的帳"
            case .ride: "記交通的帳"
            case .fun: "記玩樂的帳"
            case .shop: "記購物的帳"
            }
        }

        /// 「還差 3 份礁石，記交通的帳會拿到。」
        static func short(_ count: Int, of kind: MuseumKind) -> String {
            "還差 \(count) 份\(Museum.material(kind))，\(record(kind))會拿到。"
        }

        /// 「還差 60 張門票。有記帳的日子，隔天就有門票收。」
        static func ticketsShort(_ count: Int) -> String {
            "還差 \(Money.grouped(count)) 張門票。有記帳的日子，隔天就有門票收。"
        }

        /// 開新館：「還差 8 份。記帳、對帳、月結都會拿到，哪一種都算。」
        static func anyShort(_ count: Int) -> String {
            "還差 \(count) 份。記帳、對帳、月結都會拿到，哪一種都算。"
        }

        static let materialsEnough = "材料夠了。"
        static let ticketsEnough = "門票夠了。"

        // MARK: 要付什麼

        /// 「6 份海藻＋10 張門票。你有 4 份海藻。」
        static func cost(_ price: MuseumPrice, of kind: MuseumKind, held: Int) -> String {
            let material = Museum.material(kind)
            return "\(price.materials) 份\(material)＋\(Money.grouped(price.tickets)) 張門票。你有 \(held) 份\(material)。"
        }

        static let pay = "這次付"

        /// 讀螢幕念的：「這次付海藻 4 份、自選材料 2 份、門票 10 張」。
        static func spokenPay(_ plan: MuseumPayment, tickets: Int) -> String {
            var parts: [String] = MuseumKind.allCases.filter { plan.use[$0] > 0 }.map {
                "\(Museum.material($0)) \(plan.use[$0]) 份"
            }
            if plan.free > 0 { parts.append("\(Museum.material(nil)) \(plan.free) 份") }
            parts.append("\(MuseumHall.ticket) \(Money.grouped(tickets)) 張")
            return pay + parts.joined(separator: "、")
        }

        // MARK: 拿別的補（玩家自己按）

        /// 「用 2 份自選材料補」「拿 6 份海藻換 3 份礁石」「用 1 份自選材料補，再拿 4 份海藻換 2 份礁石」。
        static func fill(_ plan: MuseumPayment, of kind: MuseumKind) -> String {
            var parts: [String] = []
            if plan.free > 0 { parts.append("用 \(plan.free) 份\(Museum.material(nil))補") }
            if plan.swapped > 0 {
                let given: String = MuseumKind.allCases.filter { $0 != kind && plan.use[$0] > 0 }.map {
                    "\(plan.use[$0]) 份\(Museum.material($0))"
                }.joined(separator: "、")
                parts.append("拿 \(given)換 \(plan.swapped) 份\(Museum.material(kind))")
            }
            return parts.joined(separator: "，再")
        }

        /// 蓋缸視窗最下面。
        static var fillHint: String {
            "缺的材料可以用\(Museum.material(nil))補，1 份補 1 份；也可以拿別種材料換，"
                + "\(MuseumParams.standard.swap) 份換 1 份。你選了才會用。"
        }

        // MARK: 收藏

        static let fishTab = "魚"
    }

    /// 換招牌的視窗。
    enum MuseumStar {
        static let title = "換招牌"
        static let today = "今天的客人"

        /// 「攝影社，想看有大魚的缸。」
        static func guest(_ guest: MuseumGuest) -> String {
            "\(Museum.guest(guest))，\(MuseumHall.wants(guest))"
        }

        static let rule = "招牌缸對上了，那缸門票兩倍。換招牌不用東西。"

        /// 同一館有兩缸一樣的才寫第幾缸，number 從 1 開始：「第 5 缸 海藻林」。
        static func tank(_ kind: MuseumKind, number: Int?) -> String {
            number.map { "第 \($0) 缸 \(Museum.tank(kind))" } ?? Museum.tank(kind)
        }

        /// 「人氣 14　海龜、小丑魚」
        static func line(_ popularity: Int, inside: [String]) -> String {
            inside.isEmpty ? noFish : "\(MuseumHall.spokenPopularity(popularity))　\(inside.joined(separator: "、"))"
        }

        static let noFish = "還沒有魚"
        static let match = "對得上，門票兩倍"
        static let current = "現在的招牌"

        /// 對不上的缸少了什麼。
        static func lacks(_ guest: MuseumGuest) -> String {
            switch guest {
            case .school: "不到 \(MuseumParams.standard.schoolSpecies) 種魚"
            case .photo: "沒有大魚"
            case .date: "沒有沉船"
            }
        }

        // 按鈕上面那一句。

        /// 換過去明天的門票差幾張。hasRecorded：今天記過了，明天才有門票。
        static func change(_ count: Int, hasRecorded: Bool) -> String {
            let start = hasRecorded ? "換過去，" : "換過去，今天記一筆，"
            if count == 0 { return start + "明天的門票一樣多。" }
            return start + "明天\(count > 0 ? "多" : "少")收 \(Money.grouped(abs(count))) 張門票。"
        }

        static let already = "這缸現在就是招牌。"

        /// 「把招牌換給第 1 缸 海藻林」。name 有好幾館時前面帶館名。
        static func give(_ name: String) -> String { "把招牌換給\(name)" }
    }
}
