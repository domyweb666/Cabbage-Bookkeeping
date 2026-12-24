import FinanceCore

// 館、收門票、蓋缸、缸內、開新館、看魚的字。照草稿 design/aquarium/museum-app/app.js。
// 材料、缸、館、魚、客人的名字在 Words.Museum。數字一律從規則來，這裡不寫死。

extension Words {
    enum MuseumHall {
        // MARK: 上面

        static let back = "回紀錄"
        static let dex = "圖鑑"
        static let ticket = "門票"

        static func amount(_ name: String, _ count: Int) -> String { "\(name) \(Money.grouped(count))" }
        static func lockedHall(_ hall: Int) -> String { "\(Museum.hall(hall))，還沒開" }

        // MARK: 缸位上的標籤

        static let popularity = "人氣"
        static let buildHere = "蓋一缸"
        static let emptySite = "空位"
        static let swapHere = "跟這缸交換"
        static let moveHere = "搬到這裡"
        static let moving = "這一缸"
        static let pickThis = "選這缸"
        static let star = "明星"

        /// 「+10%」「−20%」。
        static func percent(_ value: Int) -> String { value < 0 ? "−\(-value)%" : "+\(value)%" }
        static func plus(_ count: Int) -> String { "+\(Money.grouped(count))" }

        /// 讀螢幕念一個缸位。number 從 1 開始。
        static func spokenSite(_ number: Int, _ parts: [String]) -> String {
            (["第 \(number) 個位子"] + parts).joined(separator: "，")
        }

        static func spokenPopularity(_ count: Int) -> String { "人氣 \(count)" }
        static func spokenNeighbor(_ percent: Int) -> String {
            percent < 0 ? "因為隔壁的缸，人氣少 \(-percent)%" : "因為隔壁的缸，人氣多 \(percent)%"
        }

        static let spokenStar = "今天的明星"
        static let spokenCanBuild = "空的，可以蓋一缸"
        static let spokenVoid = "空的，材料或門票還不夠"
        static let spokenNotWanted = "今天的客人不想看"

        // MARK: 下面的卡片

        static func coming(_ guest: MuseumGuest) -> String { "今天\(Museum.guest(guest))要來" }

        static func wants(_ guest: MuseumGuest) -> String {
            switch guest {
            case .school: "想看一缸裡有 \(MuseumParams.standard.schoolSpecies) 種魚。"
            case .photo: "想看有大魚的缸。"
            case .date: "想看有沉船的缸。"
            }
        }

        static let noneYet = "館裡還沒有。"
        static let changeStar = "換明星"
        static let starRight = "明星選對了"
        static let starWrong = "明星沒選對"

        static func bonus(_ kind: MuseumKind, _ count: Int) -> String {
            "\(Museum.tank(kind))今天多賣 \(Money.grouped(count)) 張。"
        }

        static func missed(tickets: Int) -> String {
            "昨天沒記帳，今天沒有門票。你的 \(Money.grouped(tickets)) 張都還在。"
        }

        /// 「收到 51 張了。今天記一筆，明天有 51 張門票收。」
        static func tomorrow(collected: Int, hasRecorded: Bool, tickets: Int) -> String {
            let got = collected > 0 ? "收到 \(Money.grouped(collected)) 張了。" : ""
            return got + (hasRecorded ? "今天記過了" : "今天記一筆") + "，明天有 \(Money.grouped(tickets)) 張門票收。"
        }

        static func collect(_ count: Int) -> String { "收 \(Money.grouped(count)) 張門票" }
        static func collected(_ count: Int) -> String { "收到 \(Money.grouped(count)) 張門票" }
        static let entry = "記一筆"
        static let entryAgain = "再記一筆"

        static let moveTitle = "要搬去哪裡？"
        static let moveNote = "搬家不用錢。"
        static let starTitle = "今天哪一缸當明星？"

        // MARK: 開新館

        static func canOpen(_ hall: Int) -> String { "\(Museum.hall(hall))可以開了" }
        static func building(_ hall: Int) -> String { "\(Museum.hall(hall))還在蓋" }
        static var openNote: String { "打開後多 \(MuseumParams.standard.sitesPerHall) 個位子可以蓋缸。哪一種材料都可以用。" }
        static func open(_ hall: Int) -> String { "開\(Museum.hall(hall))" }
        static func opened(_ hall: Int) -> String { "\(Museum.hall(hall))開了" }
        static let materials = "材料"
        static func progress(_ now: Int, _ need: Int) -> String { "\(Money.grouped(now)) / \(Money.grouped(need))" }
        static func spokenProgress(_ name: String, _ now: Int, _ need: Int) -> String {
            "\(name)，現在 \(Money.grouped(now))，要 \(Money.grouped(need))"
        }

        /// 「還差 20 份材料、888 張門票」。都不缺是 nil。
        static func lacking(materials: Int, tickets: Int) -> String? {
            var parts: [String] = []
            if materials > 0 { parts.append("\(Money.grouped(materials)) 份材料") }
            if tickets > 0 { parts.append("\(Money.grouped(tickets)) 張門票") }
            return parts.isEmpty ? nil : "還差 " + parts.joined(separator: "、")
        }

        // MARK: 蓋缸

        static let buildTitle = "蓋哪一種缸？"
        static func price(_ price: MuseumPrice) -> String {
            "\(price.materials) 份材料、\(Money.grouped(price.tickets)) 張門票"
        }

        static func eachTank(_ price: MuseumPrice) -> String { "一缸 " + Self.price(price) }
        static let build = "蓋"
        static let notEnough = "不夠"
        static func popularityChange(_ percent: Int) -> String { "人氣 " + Self.percent(percent) }
        static let buildHint = "隔壁放不一樣的缸，人氣會變多。放一樣的，人氣會變少。"
        static func built(_ kind: MuseumKind) -> String { "\(Museum.tank(kind))蓋好了" }
        static func spokenBuild(_ kind: MuseumKind) -> String { "蓋\(Museum.tank(kind))" }

        /// 付材料那幾行：會用掉什麼、換幾份，或還差幾份。kind 是缺的那一種。
        static func payment(_ plan: MuseumPayment, of kind: MuseumKind) -> [String] {
            guard plan.short == 0 else { return ["還差 \(plan.short) 份\(Museum.material(kind))"] }
            var used: [String] = MuseumKind.allCases.filter { plan.use[$0] > 0 }.map {
                "\(Museum.material($0)) \(plan.use[$0])"
            }
            if plan.free > 0 { used.append("萬用 \(plan.free)") }
            var lines: [String] = ["用" + used.joined(separator: "、")]
            if plan.swapped > 0 {
                lines.append("少的 \(plan.swapped) 份，用別種來換，\(MuseumParams.standard.swap) 份換 1 份")
            }
            return lines
        }

        static func ticketsShort(_ count: Int) -> String { "門票還差 \(Money.grouped(count)) 張" }

        // MARK: 缸內

        static func sells(_ count: Int) -> String { "有記帳的日子，一天賣 \(Money.grouped(count)) 張票" }
        static func fishBase(_ count: Int) -> String { "魚 \(count)" }
        static func reason(_ reason: MuseumScore.Reason) -> String {
            let params = MuseumParams.standard
            switch reason {
            case .mix: return "兩種都喜歡這裡 " + percent(params.mixPercent)
            case .different: return "隔壁是不一樣的缸 " + percent(params.differentPercent)
            case .same: return "隔壁是一樣的缸 " + percent(params.samePercent)
            }
        }

        static let setStar = "當明星"
        static let isStar = "現在是明星"
        static let move = "搬家"
        static let fishInside = "缸裡的魚"
        static func slots(_ used: Int, _ all: Int) -> String { "\(used) / \(all) 格" }
        static func spokenSlots(_ used: Int, _ all: Int) -> String { "用了 \(used) 格，共 \(all) 格" }
        static var noFish: String {
            "還沒有魚，放兩種喜歡這裡的，人氣多 \(MuseumParams.standard.mixPercent)%。"
        }

        static let take = "收起來"
        static func spokenTake(_ name: String) -> String { "把\(name)收起來" }
        static func taken(_ name: String) -> String { "\(name)收起來了" }

        static let likesHere = "喜歡這裡的魚"
        static let otherFish = "其他的魚"
        static let showOthers = "看其他的魚"
        static let littleFish = "記帳小魚"
        static let showLittle = "看記帳小魚"

        /// 「你有 1 條，占 1 格，人氣 2」
        static func fishLine(owned: Int, slots: Int, popularity: Int) -> String {
            (owned > 0 ? "你有 \(owned) 條，" : "") + "要 \(slots) 格，人氣 \(popularity)"
        }

        static func likes(_ kind: MuseumKind) -> String { "喜歡\(Museum.tank(kind))" }
        static func slotsShort(_ count: Int) -> String { "還差 \(count) 格" }
        static let noRoom = "放不下"
        static let putIn = "放進來"
        static func added(_ name: String) -> String { "\(name)放進去了" }
        static func spokenPutIn(_ name: String) -> String { "把\(name)放進來" }
        static func spokenBuy(_ thing: String, _ tickets: Int) -> String {
            "\(thing)，\(Money.grouped(tickets)) 張門票"
        }

        static let care = "整理這一缸"
        static func grow(_ slots: Int) -> String { "變大到 \(slots) 格" }
        static let grown = "變大了"

        /// 造景的名字在 Words.AquariumShop.name。
        static let decor = "裝飾"
        static let showDecor = "看其他的裝飾"
        static var shipNote: String { "\(Museum.guest(.date))想看" }
        static func decorStored(_ count: Int) -> String { "收起來的有 \(count) 個，不用門票" }
        /// 放滿時寫在清單下面。canGrow：這一缸還能不能變大。
        static func decorFull(canGrow: Bool) -> String {
            canGrow ? "放滿了。把缸變大，就能多放一個。" : "放滿了。先收一個起來，才放得下別的。"
        }

        static func starChanged(hits: Bool, guest: MuseumGuest) -> String {
            hits ? "換好了，\(Museum.guest(guest))想看這缸" : "換好了，今天的客人想看別的"
        }

        static let moved = "搬好了"
        static let saveFailed = "這次沒有存好，館裡都沒變。再按一次。"

        // MARK: 看魚

        static let look = "看魚"
        static let lookBack = "回到這一缸"
        static let previousTank = "上一缸"
        static let nextTank = "下一缸"
        static func spokenPage(_ now: Int, _ all: Int) -> String { "第 \(now) 缸，共 \(all) 缸" }
        static let size = "大小"
        static let home = "喜歡"
        static let anywhere = "都可以"
        static func sizeName(_ size: MuseumSize) -> String {
            switch size {
            case .small: "小"
            case .medium: "中"
            case .large: "大"
            }
        }
    }
}
