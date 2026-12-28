import FinanceCore

// 館、收門票、修缸、缸內、開新館、看魚的字。照草稿 design/aquarium/museum-app/app.js，
// 修缸和稱號照試玩版 design/takeover-proto-1227（2026-12-27 接手水族館）。
// 材料、缸、館、魚、客人的名字在 Words.Museum。數字一律從規則來，這裡不寫死。

extension Words {
    enum MuseumHall {
        // MARK: 上面

        static let dex = "收藏"
        static let ticket = "門票"

        static func amount(_ name: String, _ count: Int) -> String { "\(name) \(Money.grouped(count))" }
        static func lockedHall(_ hall: Int) -> String { "\(Museum.hall(hall))，還沒開" }

        // MARK: 缸位上的標籤

        static let popularity = "人氣"
        /// 布置得起的缸位寫「布置」，還不行的寫「空的缸」。
        static let buildHere = "布置"
        static let emptySite = "空的缸"
        static let brokenNote = "還沒放水"
        static let swapHere = "跟這缸對調"
        static let moveHere = "搬到這裡"
        static let moving = "這一缸"
        static let star = "招牌"

        /// 「+25%」。
        static func percent(_ value: Int) -> String { value < 0 ? "−\(-value)%" : "+\(value)%" }
        static func plus(_ count: Int) -> String { "+\(Money.grouped(count))" }

        /// 讀螢幕念一個缸位。number 從 1 開始。
        static func spokenSite(_ number: Int, _ parts: [String]) -> String {
            (["第 \(number) 個缸位"] + parts).joined(separator: "，")
        }

        static func spokenPopularity(_ count: Int) -> String { "人氣 \(count)" }
        static let spokenStar = "今天的招牌"
        static var spokenCanBuild: String { "\(emptySite)，可以布置了" }
        static var spokenVoid: String { "\(emptySite)，\(brokenNote)" }

        // MARK: 下面的卡片

        static func wants(_ guest: MuseumGuest) -> String {
            switch guest {
            case .school: "想看一缸裡有 \(MuseumParams.standard.schoolSpecies) 種魚。"
            case .photo: "想看有大魚的缸。"
            case .date: "想看有沉船的缸。"
            }
        }

        static let noneYet = "館裡還沒有。"
        static let changeStar = "換招牌"
        static let starRight = "招牌對了"
        static let starWrong = "招牌沒對上"

        static func bonus(_ kind: MuseumKind, _ count: Int) -> String {
            "\(Museum.tank(kind))今天多賣 \(Money.grouped(count)) 張。"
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

        // MARK: 開新館

        static func canOpen(_ hall: Int) -> String { "\(Museum.hall(hall))可以開了" }
        static func building(_ hall: Int) -> String { "\(Museum.hall(hall))還不能開" }
        static var openNote: String { "裡面有 \(MuseumParams.standard.sitesPerHall) 個\(emptySite)等你布置。" }
        static func open(_ hall: Int) -> String { "開\(Museum.hall(hall))" }
        static func opened(_ hall: Int) -> String { "\(Museum.hall(hall))開了" }
        static let materials = "材料"
        static func progress(_ now: Int, _ need: Int) -> String { "\(Money.grouped(now)) / \(Money.grouped(need))" }
        static func spokenProgress(_ name: String, _ now: Int, _ need: Int) -> String {
            "\(name)，現在 \(Money.grouped(now))，要 \(Money.grouped(need))"
        }

        // MARK: 布置一個缸（程式裡還是叫 build）

        static let buildTitle = "布置"
        static let buildNote = "要布置成哪一種？"
        static func price(_ price: MuseumPrice) -> String {
            "\(price.materials) 份材料、\(Money.grouped(price.tickets)) 張門票"
        }

        /// 「要布置成哪一種？布置一個要 6 份材料，加 10 張門票。」
        static func eachTank(_ price: MuseumPrice) -> String {
            "\(buildNote)布置一個要 \(price.materials) 份材料，加 \(Money.grouped(price.tickets)) 張門票。"
        }

        /// 清單上每一種旁邊：「現在有 2 個」。
        static func tankCount(_ count: Int) -> String { "現在有 \(count) 個" }
        static func built(_ kind: MuseumKind) -> String { "布置好了，是\(Museum.tank(kind))。放幾條魚進去吧" }
        static func spokenBuild(_ kind: MuseumKind) -> String { "布置成\(Museum.tank(kind))" }

        // MARK: 稱號

        /// 「海藻林專門館」，外面不帶引號。
        static func specName(_ kind: MuseumKind) -> String { "\(Museum.tank(kind))專門館" }

        /// 「同一種缸有 3 個，館就有稱號，門票會多賣。」幾個從規則來。
        static var specHint: String {
            let least = MuseumParams.standard.spec.map(\.tanks).min() ?? 0
            return "同一種缸有 \(least) 個，館就有稱號，門票會多賣。"
        }

        /// 稱號現在怎麼樣，一句話。一個缸都沒有就不說。
        static func specNow(_ spec: MuseumSpec) -> String? {
            let tank = Museum.tank(spec.kind)
            if spec.hasTitle {
                let more = spec.moreForNext.map { "\(tank)再多 \($0) 個，門票賣更多。" } ?? ""
                return "現在是「\(specName(spec.kind))」。" + more
            }
            guard spec.count > 0, let more = spec.moreForNext else { return nil }
            return "還沒有稱號。\(tank)再多 \(more) 個就有。"
        }

        // MARK: 缸內

        static func sells(_ count: Int) -> String { "有記帳的日子，一天賣 \(Money.grouped(count)) 張票" }
        static func fishBase(_ count: Int) -> String { "魚 \(count)" }
        static func reason(_ reason: MuseumScore.Reason) -> String {
            let params = MuseumParams.standard
            switch reason {
            case .mix: return "兩種都喜歡這裡 " + percent(params.mixPercent)
            }
        }

        static let setStar = "設成招牌"
        static let isStar = "現在是招牌"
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
            (owned > 0 ? "你有 \(owned) 條，" : "") + "占 \(slots) 格，人氣 \(popularity)"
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
        static let decor = "造景"
        static let showDecor = "看其他的造景"
        static var shipNote: String { "\(Museum.guest(.date))想看" }
        static func decorStored(_ count: Int) -> String { "收著 \(count) 個，不用門票" }
        /// 放滿時寫在清單下面。canGrow：這一缸還能不能變大。
        static func decorFull(canGrow: Bool) -> String {
            canGrow ? "放滿了，這一缸變大就能多放一個。" : "放滿了，收一個起來才放得下別的。"
        }

        static func starChanged(hits: Bool, guest: MuseumGuest) -> String {
            hits ? "換好了，\(Museum.guest(guest))想看這缸" : "換好了，今天的客人想看別的"
        }

        static let moved = "搬好了"
        static let saveFailed = "這次沒有存成，館裡沒有變。再按一次。"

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
