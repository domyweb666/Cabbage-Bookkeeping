import FinanceCore

// 空地（紀念品店、小吃部、休息區）的字：三選一、店的貨和補貨、升級、改蓋、設施視窗裡那一區、館上面那一條。
// 照 docs/經營成本與設施-規劃-2026-12-30.md 第二段：花的叫門票、單位是張；材料的單位是份。
// 不說庫存、上限、加成，寫「最多放 6 份」「多賣」。不說負債、欠、還。
// 數字一律從規則來，這裡不寫死。設施和結算單的字在 Words.Costs。

extension Words {
    enum Lots {
        // MARK: 名字

        static let cardTitle = "空地"
        static let cardNote = "每間館有一塊空地，可以蓋紀念品店、小吃部或休息區。"

        /// 「珊瑚館的空地」
        static func title(_ hall: Int) -> String { "\(Museum.hall(hall))的空地" }

        static func name(_ kind: MuseumLotKind) -> String {
            switch kind {
            case .gift: "紀念品店"
            case .snack: "小吃部"
            case .lounge: "休息區"
            }
        }

        /// 「紀念品店 2 級」
        static func nameLevel(_ kind: MuseumLotKind, level: Int) -> String { "\(name(kind)) \(level) 級" }

        // MARK: 還不能蓋

        /// 「先修好 3 個缸，這塊空地才能蓋。現在修好 2 個。」
        static func locked(need: Int, have: Int) -> String {
            "先修好 \(need) 個缸，這塊空地才能蓋。現在修好 \(have) 個。"
        }

        static func lockedShort(need: Int) -> String { "修好 \(need) 個缸才能蓋" }

        // MARK: 三選一

        /// 視窗標題下面那一行：「要 4 份材料、200 張門票，三種一樣。」
        static func chooseNote(_ price: MuseumPrice) -> String { Costs.price(price) + "，三種一樣。" }

        /// 每一種旁邊的小標，一眼看出差在哪。
        static func mark(_ kind: MuseumLotKind) -> String {
            switch kind {
            case .gift: "賣得多"
            case .snack: "貨用得久"
            case .lounge: "不用貨"
            }
        }

        /// 「每 100 張門票多賣 6 張」
        static func sells(_ percent: Int) -> String { "每 100 張門票多賣 \(percent) 張" }

        /// 「一份貝殼開 1 天，最多放 6 份」
        static func goods(_ kind: MuseumKind, days: Int, room: Int) -> String {
            "一份\(Museum.material(kind))開 \(days) 天，最多放 \(room) 份"
        }

        /// 「每間店多賣 5%，門票也多賣 1%」
        static func lounge(boost: Int, own: Int) -> String { "每間店多賣 \(boost)%，門票也多賣 \(own)%" }

        /// 「照今天的客人，開張一天大約多賣 12 張」
        static func shopGuess(_ tickets: Int) -> String {
            "照今天的客人，開張一天大約多賣 \(Money.grouped(tickets)) 張"
        }

        /// 「照今天的客人，一天門票大約多 3 張」
        static func loungeGuess(_ tickets: Int) -> String {
            "照今天的客人，一天門票大約多 \(Money.grouped(tickets)) 張"
        }

        static let chooseHint = "一塊空地只能蓋一種，蓋好之後還可以改蓋別種。材料哪一種都可以。"
        static let pickFirst = "先選一種"
        static func build(_ kind: MuseumLotKind) -> String { "蓋\(name(kind))" }
        static func built(_ kind: MuseumLotKind) -> String { "\(name(kind))蓋好了" }

        static func pickSpoken(_ kind: MuseumLotKind, lines: [String]) -> String {
            ([name(kind), mark(kind)] + lines).joined(separator: "，")
        }

        // MARK: 蓋好的店

        static let hasStock = "有貨"
        static let noStock = "沒貨"
        static let openToday = "今天開張了。"
        static let openWhenRecorded = "店裡有貨。今天記一筆，館開了店就開張。"
        static let closedNoStock = "店裡沒貨，先休息。補了貨，開館的日子就會開張。"

        static let stockTitle = "貨"

        /// 「貨：2／6 份，還能開 2 天」。沒貨只寫前半。
        static func stock(items: Int, room: Int, days: Int) -> String {
            let first = "貨：\(items)／\(room) 份"
            return days > 0 ? first + "，還能開 \(days) 天" : first
        }

        /// 「一份貝殼大約換 18 張門票」
        static func perItem(_ kind: MuseumKind, tickets: Int) -> String {
            "一份\(Museum.material(kind))大約換 \(Money.grouped(tickets)) 張門票"
        }

        /// 「你手上有 5 份貝殼、2 份自選材料」
        static func holding(_ kind: MuseumKind, own: Int, free: Int) -> String {
            var text = "你手上有 \(own) 份\(Museum.material(kind))"
            if free > 0 { text += "、\(free) 份\(Museum.material(nil))" }
            return text
        }

        static func restock(_ items: Int) -> String { "補 \(items) 份" }

        static func restockSpoken(_ kind: MuseumLotKind, items: Int) -> String {
            "\(name(kind))補 \(items) 份貨"
        }

        static func restocked(_ items: Int) -> String { "補了 \(items) 份貨" }

        /// 「放滿了，最多放 6 份。」
        static func full(_ room: Int) -> String { "放滿了，最多放 \(room) 份。" }

        /// 「你手上沒有貝殼了。記購物的帳會拿到，自選材料也可以當貨。」
        static func noGoods(_ kind: MuseumKind) -> String {
            "你手上沒有\(Museum.material(kind))了。\(record(kind))會拿到，\(Museum.material(nil))也可以當貨。"
        }

        /// 「先用貝殼，沒有才用自選材料。」
        static func restockOrder(_ kind: MuseumKind) -> String {
            "先用\(Museum.material(kind))，沒有才用\(Museum.material(nil))。"
        }

        /// 記哪一類的帳會拿到這種材料。跟 Words.MuseumNeeds 說的一樣。
        private static func record(_ kind: MuseumKind) -> String {
            switch kind {
            case .food: "記吃喝的帳"
            case .ride: "記交通的帳"
            case .fun: "記玩樂的帳"
            case .shop: "記購物的帳"
            }
        }

        // MARK: 休息區

        static func loungeNow(boost: Int, own: Int) -> String { "現在：" + lounge(boost: boost, own: own) }
        static let loungeAlone = "館裡還沒有店，現在多的只有門票。"

        // MARK: 升級

        static let upgradeTitle = "升級"

        /// 「升到 2 級：」後面接那一級換到什麼。
        static func next(_ level: Int, _ effect: String) -> String { "升到 \(level) 級：" + effect }

        /// 小吃部升級換到的：「一份海藻開 3 天」
        static func lasts(_ kind: MuseumKind, days: Int) -> String { "一份\(Museum.material(kind))開 \(days) 天" }

        static let top = "已經是最高級了。"
        static func upgraded(_ kind: MuseumLotKind, level: Int) -> String { "\(name(kind))升到 \(level) 級了" }

        static func upgradeSpoken(_ kind: MuseumLotKind, level: Int, price: MuseumPrice) -> String {
            "\(name(kind))\(Costs.upgrade(level))，\(Costs.price(price))"
        }

        // MARK: 改蓋

        static let changeTitle = "改蓋別種"

        /// 「改蓋要 30 張門票，不用材料。等級留著，店裡剩的貨會退回你手上。」
        static func changeNote(tickets: Int, isShop: Bool) -> String {
            let first = "改蓋要 \(Money.grouped(tickets)) 張門票，不用材料。等級留著"
            return isShop ? first + "，店裡剩的貨會退回你手上。" : first + "。"
        }

        static func changeTo(_ kind: MuseumLotKind) -> String { "改成\(name(kind))" }
        static func changeAsk(_ kind: MuseumLotKind) -> String { "改成\(name(kind))？" }
        static let changeGo = "改蓋"
        static func changed(_ kind: MuseumLotKind) -> String { "改成\(name(kind))了" }
        static func changeShort(_ tickets: Int) -> String { "還差 \(Money.grouped(tickets)) 張門票" }

        /// 確認那一句：「要付 30 張門票。等級留著（2 級）。店裡剩的 2 份貝殼會退回你手上。」後面接新的那一種做什麼。
        static func changeBody(tickets: Int, level: Int, refund: Int, goods: MuseumKind?, effect: String) -> String {
            var text = "要付 \(Money.grouped(tickets)) 張門票。等級留著（\(level) 級）。"
            if let goods, refund > 0 { text += "店裡剩的 \(refund) 份\(Museum.material(goods))會退回你手上。" }
            return text + effect
        }

        // MARK: 設施視窗

        /// 今天的門票那張單子多的一行。
        static let billShop = "店和休息區多賣的"

        static let rowEmpty = "還沒蓋"
        static let rowCanBuild = "可以蓋了"

        /// 「紀念品店 1 級，貨 2／6 份」
        static func rowShop(_ kind: MuseumLotKind, level: Int, items: Int, room: Int) -> String {
            nameLevel(kind, level: level) + "，貨 \(items)／\(room) 份"
        }

        static func rowSpoken(hall: Int, detail: String) -> String { "\(title(hall))，\(detail)" }

        // MARK: 館上面那一條

        /// 「紀念品店沒貨了」
        static func chipRestock(_ kind: MuseumLotKind) -> String { "\(name(kind))沒貨了" }

        /// 「珊瑚館有空地可以蓋」
        static func chipBuildReady(_ hall: Int) -> String { "\(Museum.hall(hall))有空地可以蓋" }

        /// 「下一樣：珊瑚館的空地」
        static func chipNextBuild(_ hall: Int) -> String { "下一樣：\(title(hall))" }

        /// 「下一樣：紀念品店 2 級」
        static func chipNextUpgrade(_ kind: MuseumLotKind, level: Int) -> String {
            "下一樣：\(nameLevel(kind, level: level))"
        }

        static func chipUpgradeReady(_ kind: MuseumLotKind, level: Int) -> String {
            "\(name(kind))可以升 \(level) 級了"
        }

        static func chipSpoken(_ title: String, now: Int, need: Int, materials: Int) -> String {
            var text = "\(title)，門票 \(Money.grouped(now))，要 \(Money.grouped(need))"
            if materials > 0 { text += "，" + Costs.chipMaterials(materials) }
            return text
        }
    }
}
