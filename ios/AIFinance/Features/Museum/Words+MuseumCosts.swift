import FinanceCore

// 開銷（飼料、水電）、今天的門票怎麼算、設施（售票亭、過濾機房，和後面四樣共用的那幾句）的字。
// 飼料間、導覽板、繁殖室、表演池自己的字在 Words+MuseumLate.swift。
// 照 docs/經營成本與設施-規劃-2026-12-30.md：不說負債、欠、還。花的一律叫門票，單位是張。
// 數字一律從規則來，這裡不寫死。
// 這個 enum 叫 Costs 不叫 MuseumCosts：在 extension Words 裡面寫 MuseumCosts 要指到 FinanceCore 的規則。

extension Words {
    enum Costs {
        // MARK: 設施

        static let title = "設施"

        static func facility(_ facility: MuseumFacility) -> String {
            switch facility {
            case .booth: "售票亭"
            case .filter: "過濾機房"
            case .pantry: "飼料間"
            case .board: "導覽板"
            case .nursery: "繁殖室"
            case .pool: "表演池"
            }
        }

        static func level(_ level: Int) -> String { "\(level) 級" }
        static let top = "已滿"

        static let notYet = "還沒升級"

        /// 後面四樣還沒蓋的時候。
        static let notBuilt = "還沒蓋"

        /// 「現在：門票多賣 8%」。effect 是那一級做到多少（MuseumFacilityFacts.effect）。
        static func now(_ effect: String) -> String { "現在：" + effect }

        /// 「升到 2 級：門票多賣 16%」「蓋好是 1 級：飼料少 20%」
        static func next(_ facility: MuseumFacility, level: Int, effect: String) -> String {
            level == 1 && !facility.isThereFromStart ? "蓋好是 1 級：" + effect : "升到 \(level) 級：" + effect
        }

        /// 這一級做到多少。days 只有繁殖室要：每幾個開館日生一隻。
        static func effect(_ facility: MuseumFacility, percent: Int, days: Int = 0) -> String {
            switch facility {
            case .booth: "門票多賣 \(percent)%"
            case .filter: "水電少 \(percent)%"
            case .pantry: "飼料少 \(percent)%"
            case .board: "對上客人的缸，多賣的再多 \(percent)%"
            case .nursery: "每 \(days) 個開館日生一隻小魚，\(percent)% 的機會是大魚"
            case .pool: "特展日門票多賣 \(percent)%"
            }
        }

        /// 清單上一句這樣設施做什麼，不帶數字。
        static func does(_ facility: MuseumFacility) -> String {
            switch facility {
            case .booth: "門票多賣一點"
            case .filter: "水電用得少"
            case .pantry: "飼料用得少"
            case .board: "對上客人的缸賣得更多"
            case .nursery: "每隔幾個開館日生一隻小魚"
            case .pool: "每週一場特展，那天門票多賣"
            }
        }

        /// 「水電現在 12 張，升級後 9 張。」
        static func powerChange(now: Int, after: Int) -> String {
            "水電現在 \(Money.grouped(now)) 張，升級後 \(Money.grouped(after)) 張。"
        }

        /// 還沒有水電要付的時候，過濾機房先不用升。
        static let filterIdle = "現在沒有水電要付，還用不到。"

        static func price(_ price: MuseumPrice) -> String {
            "要 \(price.materials) 份材料、\(Money.grouped(price.tickets)) 張門票"
        }

        static func upgrade(_ level: Int) -> String { "升到 \(level) 級" }

        /// 按鈕上的字：後面四樣的第一級是「蓋飼料間」，其他是「升到 2 級」。
        static func upgrade(_ facility: MuseumFacility, level: Int) -> String {
            level == 1 && !facility.isThereFromStart ? "蓋\(Self.facility(facility))" : upgrade(level)
        }

        /// 「還差 3 份材料、720 張門票」。夠了的不寫。
        static func short(materials: Int, tickets: Int) -> String {
            var parts: [String] = []
            if materials > 0 { parts.append("\(materials) 份材料") }
            if tickets > 0 { parts.append("\(Money.grouped(tickets)) 張門票") }
            return "還差 " + parts.joined(separator: "、")
        }

        static func upgradeSpoken(_ facility: MuseumFacility, level: Int, price: MuseumPrice) -> String {
            level == 1 && !facility.isThereFromStart
                ? "\(upgrade(facility, level: level))，\(Self.price(price))"
                : "\(Self.facility(facility))\(upgrade(level))，\(Self.price(price))"
        }

        static let materialsNote = "材料哪一種都可以，會先用你手上最多的那一種。"
        static func upgraded(_ facility: MuseumFacility, level: Int) -> String {
            level == 1 && !facility.isThereFromStart
                ? "\(Self.facility(facility))蓋好了"
                : "\(Self.facility(facility))升到 \(level) 級了"
        }

        // MARK: 館上面那一條

        /// 「下一樣：售票亭 2 級」
        static func chipNext(_ facility: MuseumFacility, level: Int) -> String {
            level == 1 && !facility.isThereFromStart
                ? "下一樣：蓋\(Self.facility(facility))"
                : "下一樣：\(Self.facility(facility)) \(level) 級"
        }

        /// 「180 / 900 張」
        static func chipTickets(_ now: Int, _ need: Int) -> String { MuseumHall.progress(now, need) + " 張" }
        static func chipMaterials(_ short: Int) -> String { "材料還差 \(short) 份" }
        static func chipReady(_ facility: MuseumFacility, level: Int) -> String {
            level == 1 && !facility.isThereFromStart
                ? "可以蓋\(Self.facility(facility))了"
                : "\(Self.facility(facility))可以升 \(level) 級了"
        }

        static func chipSpoken(_ facility: MuseumFacility, level: Int, now: Int, need: Int, materials: Int) -> String {
            var text = "下一樣設施：\(Self.facility(facility)) \(level) 級，"
            text += "門票 \(Money.grouped(now))，要 \(Money.grouped(need))"
            if materials > 0 { text += "，" + chipMaterials(materials) }
            return text
        }

        // MARK: 今天的門票

        static let billTitle = "今天的門票"
        static let billOpen = "今天開館了，下面是照現在的樣子算的，明天可以收。"
        static let billClosed = "今天記一筆才開館。沒開館的日子不賣門票，也沒有開銷。"
        static let sold = "門票"
        static let feed = "飼料"
        static let power = "水電"
        static let net = "實收"
        static func tickets(_ count: Int) -> String { "\(Money.grouped(count)) 張" }
        static func minus(_ count: Int) -> String { (count > 0 ? "−" : "") + "\(Money.grouped(count)) 張" }
        static func rowSpoken(_ name: String, _ count: Int, isCost: Bool) -> String {
            "\(name)，\(isCost ? "扣 " : "")\(Money.grouped(count)) 張"
        }

        static let billNote = "開銷只從當天賣的門票裡出，存起來的門票不會少。"
        static let waived = "今天賣的門票不夠付開銷，付到 0 張就停，剩下的不用補。"

        /// 今天卡那一句後面接的：「賣 120 張，飼料 15、水電 12、薪水 8。」沒扣到的那一種不寫。
        /// 賣的減掉後面幾樣，就是前面那一句的實收。
        /// 特展日再多一段：「賣 180 張（特展多賣 60 張），…」
        static func breakdown(sold: Int, feed: Int, power: Int, salary: Int, show: Int = 0) -> String {
            var parts: [String] = []
            if feed > 0 { parts.append("\(Self.feed) \(Money.grouped(feed))") }
            if power > 0 { parts.append("\(Self.power) \(Money.grouped(power))") }
            if salary > 0 { parts.append("\(Staff.billSalary) \(Money.grouped(salary))") }
            let extra = show > 0 ? "（\(Late.billShow) \(Money.grouped(show)) 張）" : ""
            return "賣 \(Money.grouped(sold)) 張\(extra)，" + parts.joined(separator: "、") + "。"
        }

        // MARK: 第一次有開銷

        static let noteTitle = "開館開始有開銷了"
        static let noteBody = "魚要吃飼料，缸要水電。有記帳的那天才開館，開銷從當天賣的門票裡出，存起來的門票不會少；"
            + "沒記帳的日子休館，不算。升級過濾機房可以省水電。"
        static let noteGo = "看設施"
        static let noteOK = "知道了"
    }
}
