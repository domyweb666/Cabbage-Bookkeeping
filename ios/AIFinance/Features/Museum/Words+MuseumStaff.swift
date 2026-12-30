import FinanceCore

// 員工（售票員、飼育員、導覽員、採購員）的字：設施視窗裡那一區、員工的視窗、館上面那一條、換日後那一句、第一次能請人的說明。
// 照 docs/經營成本與設施-規劃-2026-12-30.md 第三段：花的叫門票、單位是張；等級寫「幾級」；材料和貨的單位是份。
// 不說負債、欠、還。數字一律從規則來，這裡不寫死。結算單的字在 Words.Costs。
extension Words {
    enum Staff {
        // MARK: 名字

        static let cardTitle = "員工"
        static let cardNote = "四種各請一位，全館一起用。開館的日子要付薪水，從當天賣的門票裡出。"

        /// 還沒開第 2 館，整區只有這一句。
        static let locked = "開了第二間館就能請人。"

        static func name(_ kind: MuseumStaffKind) -> String {
            switch kind {
            case .clerk: "售票員"
            case .keeper: "飼育員"
            case .guide: "導覽員"
            case .buyer: "採購員"
            }
        }

        /// 清單上一句這位做什麼，不帶數字。
        static func does(_ kind: MuseumStaffKind) -> String {
            switch kind {
            case .clerk: "幫你收門票，門票也多賣一點"
            case .keeper: "照顧魚，飼料用得少"
            case .guide: "多帶客人去看今天想看的缸"
            case .buyer: "店沒貨的時候幫你補貨"
            }
        }

        /// 這一級做到多少。「開館的日子幫你收門票，門票多賣 4%」
        static func effect(_ kind: MuseumStaffKind, amount: Int) -> String {
            switch kind {
            case .clerk: "開館的日子幫你收門票，門票多賣 \(amount)%"
            case .keeper: "飼料少 \(amount)%"
            case .guide: "多帶客人看 \(amount) 個今天想看的缸"
            case .buyer: "店沒貨就補一份，一天顧 \(amount) 間店"
            }
        }

        // MARK: 現況

        static let notHired = "還沒請"
        static let away = "已請走"
        static let canHire = "可以請了"
        static let canTrain = "可以培訓"

        /// 「已請走，2 級」
        static func awayLevel(_ level: Int) -> String { "\(away)，\(level) 級" }

        /// 「薪水：開館一天 3 張」
        static func salary(_ tickets: Int) -> String { "薪水：開館一天 \(Money.grouped(tickets)) 張" }

        /// 清單那一列念出來的。
        static func rowSpoken(_ kind: MuseumStaffKind, status: String, salary: String) -> String {
            "\(name(kind))，\(status)，\(does(kind))，\(salary)"
        }

        // MARK: 員工的視窗

        static func now(_ effect: String) -> String { "現在：" + effect }

        /// 「請來是 1 級：飼料少 30%」
        static func hireLine(_ effect: String) -> String { "請來是 1 級：" + effect }

        /// 「請回來是 2 級：飼料少 50%」
        static func backLine(_ level: Int, _ effect: String) -> String { "請回來是 \(level) 級：" + effect }

        /// 「培訓到 2 級：飼料少 50%」
        static func trainLine(_ level: Int, _ effect: String) -> String { "培訓到 \(level) 級：" + effect }

        /// 「薪水從開館一天 3 張變 5 張。」
        static func salaryChange(now: Int, after: Int) -> String {
            "薪水從開館一天 \(Money.grouped(now)) 張變 \(Money.grouped(after)) 張。"
        }

        /// 「飼料現在 15 張，請了以後 10 張。」
        static func feedChange(now: Int, after: Int, isTraining: Bool) -> String {
            "飼料現在 \(Money.grouped(now)) 張，\(isTraining ? "培訓後" : "請了以後") \(Money.grouped(after)) 張。"
        }

        static let clerkNote = "有售票員的日子，門票會直接進來，不用再按收門票。"
        static let guideNote = "招牌缸照常多賣，導覽員帶的是另外的缸，人氣高的先帶。"
        static let buyerNote = "只用那間店賣的那一種材料，自選材料不動。手上沒有就不補。"

        /// 「要 150 張門票」
        static func price(_ tickets: Int) -> String { "要 \(Money.grouped(tickets)) 張門票" }

        static func short(_ tickets: Int) -> String { "還差 \(Money.grouped(tickets)) 張門票" }

        static func hire(_ kind: MuseumStaffKind) -> String { "請\(name(kind))" }
        static let back = "請回來"
        static func train(_ level: Int) -> String { "培訓到 \(level) 級" }

        static func trainSpoken(_ kind: MuseumStaffKind, level: Int, tickets: Int) -> String {
            "\(name(kind))\(train(level))，\(price(tickets))"
        }

        static let trainTitle = "培訓"
        static let top = "已經是最高級了。"

        static let payTitle = "薪水"
        static let payNote = "薪水排在飼料、水電後面，從當天賣的門票裡出，付到 0 張就停。存起來的門票不會少，休館的日子不用付。"

        // MARK: 請走

        static let dismissTitle = "請走"

        /// 「請走以後沒有幫忙，也不用付薪水。不退門票，等級留著；之後請回來要再付 150 張門票。」
        static func dismissNote(back tickets: Int) -> String {
            "請走以後沒有幫忙，也不用付薪水。不退門票，等級留著；之後請回來要再付 \(Money.grouped(tickets)) 張門票。"
        }

        static func dismiss(_ kind: MuseumStaffKind) -> String { "請走\(name(kind))" }
        static func dismissAsk(_ kind: MuseumStaffKind) -> String { "請走\(name(kind))？" }
        static let dismissGo = "請走"

        /// 確認那一句。
        static func dismissBody(level: Int, back tickets: Int) -> String {
            "不退門票。等級留著（\(level) 級）。之後請回來要再付 \(Money.grouped(tickets)) 張門票。"
        }

        /// 請走的人：「已經請走了，現在沒有幫忙，也不用付薪水。」
        static let awayNote = "已經請走了，現在沒有幫忙，也不用付薪水。"

        // MARK: 做完說一句

        static func hired(_ kind: MuseumStaffKind) -> String { "\(name(kind))來上班了" }
        static func trained(_ kind: MuseumStaffKind, level: Int) -> String { "\(name(kind))升到 \(level) 級了" }
        static func dismissed(_ kind: MuseumStaffKind) -> String { "\(name(kind))請走了" }
        static func cameBack(_ kind: MuseumStaffKind) -> String { "\(name(kind))回來上班了" }

        // MARK: 結算單、換日後那一句

        static let billSalary = "薪水"

        /// 「售票員幫你收了 120 張門票」
        static func collected(_ tickets: Int) -> String { "售票員幫你收了 \(Money.grouped(tickets)) 張門票" }

        /// 「採購員補了 1 份貨」
        static func restocked(_ items: Int) -> String { "採購員補了 \(items) 份貨" }

        /// 兩件事接成一句，0 的不寫。兩個都是 0 回 nil。
        static func report(collected tickets: Int, restocked items: Int) -> String? {
            var parts: [String] = []
            if tickets > 0 { parts.append(collected(tickets)) }
            if items > 0 { parts.append(restocked(items)) }
            return parts.isEmpty ? nil : parts.joined(separator: "，") + "。"
        }

        /// 設施視窗員工那一區上面：「上次開館：售票員幫你收了 120 張門票，採購員補了 1 份貨。」
        static func lastOpen(_ report: String) -> String { "上次開館：" + report }

        /// 店沒貨，但採購員開館那天會補。
        static let buyerWill = "採購員會補"
        static let buyerWillLine = "店裡沒貨。開館的日子採購員會先補一份再開張。"

        // MARK: 館上面那一條

        /// 「下一樣：請售票員」「下一樣：售票員培訓到 2 級」
        static func chipNext(_ kind: MuseumStaffKind, level: Int) -> String {
            level <= 1 ? "下一樣：請\(name(kind))" : "下一樣：\(name(kind))培訓到 \(level) 級"
        }

        /// 「可以請售票員了」「售票員可以培訓到 2 級了」
        static func chipReady(_ kind: MuseumStaffKind, level: Int) -> String {
            level <= 1 ? "可以請\(name(kind))了" : "\(name(kind))可以培訓到 \(level) 級了"
        }

        // MARK: 第一次能請人

        static let noteTitle = "可以請人了"
        static let noteBody = "開了第二間館，可以請售票員、飼育員、導覽員、採購員來幫忙。請人要門票；"
            + "開館的日子要付薪水，從當天賣的門票裡出，存起來的門票不會少。"
        static let noteGo = "看員工"
        static let noteOK = "知道了"
    }
}
