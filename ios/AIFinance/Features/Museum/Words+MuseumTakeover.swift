import FinanceCore

// 開場的卡、舊玩家的說明、開館布置、六塊、星等、稱號、加碼布置、開館的字。
// 照 docs/新開始-規劃-2026-12-28.md：不說負債、還錢、快倒閉。
// 材料、缸、館的名字在 Words.Museum。數字一律從規則來，這裡不寫死。
// 這個 enum 叫 Takeover 不叫 MuseumTakeover：在 extension Words 裡面寫 MuseumTakeover 要指到 FinanceCore 的規則。

extension Words {
    enum Takeover {
        // MARK: 一打開

        static let letterTitle = "你的水族館，今天開始"

        /// 開場那張卡，一段一句。tanks 是現在有幾個缸、fish 是幾條魚。
        static func letterLines(tanks: Int, fish: Int) -> [String] {
            [
                "館是空的，先有\(spoken(tanks))個缸、\(spoken(fish))條魚。",
                "記一筆帳就有材料，拿來布置下一個缸。",
                "慢慢來，想到再記就好。",
            ]
        }

        static let letterGo = "開始布置"
        static let letterSaid = "館是你的了，先記一筆吧"

        static let noteTitle = "水族館改規則了"

        /// 舊玩家的說明。count 是開館布置幾樣、tanks 是同一種缸幾個才有稱號。
        static func noteLines(count: Int, tanks: Int) -> [String] {
            [
                "你的缸、魚、材料、門票都還在，開過的館也照樣開著。",
                "多了開館布置：招牌、門口的燈、售票口這些，一共 \(count) 樣，用門票裝上，每裝一樣館會亮一塊。沒有期限。",
                "隔壁缸不再互相加減人氣。同一種缸有 \(tanks) 個，館會有稱號，門票多賣。",
            ]
        }

        static let noteGo = "知道了"

        /// 信裡的數量用國字，兩個以上才順：「五個」「兩條」。超過十就寫數字。
        private static func spoken(_ count: Int) -> String {
            let words = ["零", "一", "兩", "三", "四", "五", "六", "七", "八", "九", "十"]
            return words.indices.contains(count) ? words[count] : " \(count) "
        }

        // MARK: 六塊

        static func piece(_ piece: MuseumPiece) -> String {
            switch piece {
            case .sign: "招牌"
            case .lamps: "門口的燈"
            case .booth: "售票口"
            case .windows: "大廳的窗"
            case .wall: "外牆"
            case .roof: "屋頂"
            }
        }

        static func pieceLit(_ piece: MuseumPiece) -> String { "\(Self.piece(piece)) 亮了" }
        static func pictureSpoken(_ lit: Int) -> String { "水族館的樣子，亮了 \(lit) 塊" }
        /// 畫在圖上的字。
        static let signText = "水 族 館"
        static let boothText = "售票"

        // MARK: 開館布置

        static let setupTitle = "開館布置"
        static func setupProgress(_ done: Int, _ count: Int) -> String { "裝好 \(done)／\(count)" }
        static func setupNext(_ tickets: Int, _ piece: MuseumPiece) -> String {
            "下一個：\(Self.piece(piece))，\(Money.grouped(tickets)) 張門票"
        }

        static func install(_ tickets: Int, _ piece: MuseumPiece) -> String {
            "裝上\(Self.piece(piece))（\(Money.grouped(tickets)) 張）"
        }

        static func ticketsShort(_ tickets: Int) -> String { "門票還差 \(Money.grouped(tickets)) 張" }
        /// 手上不夠，可是有門票等著收。
        static func collectFirst(_ tickets: Int) -> String {
            "還有 \(Money.grouped(tickets)) 張門票沒收，先回館裡收門票。"
        }

        static func setupDone(_ count: Int) -> String { "\(count) 樣都裝好了，正式開幕！" }
        static func installed(_ piece: MuseumPiece) -> String { "\(Self.piece(piece))裝好了" }

        // MARK: 星等

        static func starsTitle(_ stars: Int) -> String { "\(stars) 星水族館" }
        /// 上面那顆按鈕。
        static func starsShort(_ stars: Int) -> String { "\(stars) 星" }
        static func starsSpoken(_ stars: Int, canInstall: Bool) -> String {
            starsTitle(stars) + (canInstall ? "，可以裝一樣布置" : "")
        }

        static func needsTitle(_ next: Int) -> String { "升 \(next) 星還差" }

        /// 升下一顆星的一個條件。夠了的寫現在有多少，不夠的寫還差多少。
        static func need(_ item: MuseumStarNeeds.Item) -> String {
            switch item.key {
            case .tanks:
                item.isMet ? "布置好的缸有 \(item.have) 個了" : "再布置 \(item.short) 個缸"
            case .popularity:
                item.isMet
                    ? "人氣到 \(Money.grouped(item.need)) 了"
                    : "人氣再多 \(Money.grouped(item.short))（現在 \(Money.grouped(item.have))）"
            case .paid:
                item.isMet ? "開館布置裝了 \(item.have) 樣" : "開館布置再裝 \(item.short) 樣"
            case .refits:
                item.isMet ? "加碼布置做了 \(item.have) 項" : "加碼布置再做 \(item.short) 項"
            }
        }

        static func needSpoken(_ item: MuseumStarNeeds.Item) -> String {
            need(item) + (item.isMet ? "，夠了" : "，還沒夠")
        }

        static func starsTop(_ stars: Int) -> String { "\(stars) 星了，館已經是最亮的樣子。" }
        static func hallHint(stars: Int, hall: Int) -> String { "到 \(stars) 星就能開\(Museum.hall(hall))。" }
        static func starsUp(_ stars: Int) -> String { "升到 \(stars) 星了" }
        static func starsUpOpens(_ stars: Int, hall: Int) -> String {
            "升到 \(stars) 星了，可以開\(Museum.hall(hall))了"
        }

        // MARK: 稱號

        static func title(_ kind: MuseumKind) -> String { "「\(Museum.tank(kind))專門館」" }
        static func titleExtra(_ tickets: Int) -> String { "每天多賣 \(Money.grouped(tickets)) 張門票" }
        static func noTitle(_ kind: MuseumKind, more: Int) -> String {
            "還沒有稱號。\(Museum.tank(kind))再多 \(more) 個就有。"
        }

        // MARK: 裝修

        static let refitTitle = "加碼布置"
        static func refit(_ refit: MuseumRefit) -> String {
            switch refit {
            case .carpet: "新地毯"
            case .lamp: "水母燈"
            case .screen: "海底大螢幕"
            }
        }

        static let refitNote = "做了客人會變多"
        static let refitDoneNote = "做好了，客人變多了"
        static let refitDone = "做好了"
        static func refitPrice(_ tickets: Int) -> String { "\(Money.grouped(tickets)) 張" }
        static func refitSpoken(_ refit: MuseumRefit, _ tickets: Int) -> String {
            "\(Self.refit(refit))，\(Money.grouped(tickets)) 張門票"
        }

        static func refitSaid(_ refit: MuseumRefit) -> String { "\(Self.refit(refit))做好了" }

        // MARK: 開館

        static func openTitle(_ hall: Int) -> String { "開\(Museum.hall(hall))" }
        static func openReady(stars: Int, hall: Int) -> String {
            "館升到 \(stars) 星，\(Museum.hall(hall))可以開了。"
        }

        static func openInside(sites: Int, tickets: Int) -> String {
            "裡面有 \(sites) 個空的缸等你布置。開館要 \(Money.grouped(tickets)) 張門票。"
        }

        static let openStars = "星等"
        static let openTickets = "門票"
        static func openStarsNow(_ now: Int, _ need: Int) -> String { "現在 \(now) 星，要 \(need) 星" }
        static func openTicketsNow(_ now: Int, _ need: Int) -> String {
            "\(Money.grouped(now)) / \(Money.grouped(need))"
        }

        static func openTicketsSpoken(_ now: Int, _ need: Int) -> String {
            "門票，現在 \(Money.grouped(now))，要 \(Money.grouped(need))"
        }

        static func openButton(_ tickets: Int) -> String { "開館（\(Money.grouped(tickets)) 張）" }
        static func openNeedsStars(_ stars: Int) -> String { "要 \(stars) 星才能開" }
        static func hallOpened(_ hall: Int) -> String { "\(Museum.hall(hall))開了，裡面的缸等你布置" }

        // MARK: 收門票

        /// 「收到 57 張門票。「海藻林專門館」的名氣多 5 張，加碼布置多 2 張」
        static func collected(_ total: Int, kind: MuseumKind, spec: Int, refit: Int) -> String {
            var parts: [String] = []
            if spec > 0 { parts.append("\(title(kind))的名氣多 \(Money.grouped(spec)) 張") }
            if refit > 0 { parts.append("加碼布置多 \(Money.grouped(refit)) 張") }
            let first = "收到 \(Money.grouped(total)) 張門票"
            return parts.isEmpty ? first : first + "。" + parts.joined(separator: "，")
        }
    }
}
