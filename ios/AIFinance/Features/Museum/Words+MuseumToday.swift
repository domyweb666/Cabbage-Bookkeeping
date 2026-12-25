import FinanceCore

// 館下面那張今天卡的字（多米 2026-12-25 介面重新規劃，還是草稿）。
// 材料、缸、館的名字在 Words.Museum，客人那兩句在 Words.MuseumStar，換招牌、收門票、看魚這些按鈕沿用 Words.MuseumHall。

extension Words {
    enum MuseumToday {
        static let title = "今天"

        // 今天的材料。

        static let taken = "已拿到"
        static func noSpendSpoken(_ count: Int) -> String {
            "\(MuseumHome.noSpend)，拿 \(count) 份\(Museum.material(nil))"
        }
        static func noSpendTaken(_ count: Int) -> String {
            "\(MuseumHome.noSpend)，拿到 \(count) 份\(Museum.material(nil))"
        }

        /// 三格給讀螢幕念的。number 從 1 開始。
        static func slotWaiting(_ number: Int, _ count: Int) -> String { "今天第 \(number) 筆，\(count) 份，還沒拿" }
        static func slotTaken(_ number: Int, _ count: Int, _ gain: MuseumGain?) -> String {
            "今天第 \(number) 筆，拿到 \(count) 份" + (gain.map { Museum.material($0.kind) } ?? "材料")
        }

        // 對帳、月結。

        static func reconcile(_ count: Int) -> String { "這週對帳，拿 \(count) 份\(Museum.material(nil))" }
        static func monthClose(_ month: String, _ count: Int) -> String {
            "月結 \(Days.shortMonth(of: month))，拿 \(count) 份\(Museum.material(nil))"
        }
        /// 兩件擠在同一排時的短字。
        static func reconcileShort(_ count: Int) -> String { "對帳 +\(count)" }
        static func monthCloseShort(_ count: Int) -> String { "月結 +\(count)" }

        // 下一個目標。

        static func buildNeeds(_ kind: MuseumKind, materials: Int, tickets: Int) -> String {
            needs("蓋\(Museum.tank(kind))", materials, Museum.material(kind), tickets)
        }
        static func openNeeds(_ hall: Int, materials: Int, tickets: Int) -> String {
            needs("開\(Museum.hall(hall))", materials, "材料", tickets)
        }

        /// 「蓋海藻林，還差 4 份海藻、6 張門票。」
        private static func needs(_ what: String, _ materials: Int, _ name: String, _ tickets: Int) -> String {
            var parts: [String] = []
            if materials > 0 { parts.append("\(materials) 份\(name)") }
            if tickets > 0 { parts.append("\(Money.grouped(tickets)) 張門票") }
            return "\(what)，還差 " + parts.joined(separator: "、") + "。"
        }

        static func canBuild(_ kind: MuseumKind) -> String { "蓋\(Museum.tank(kind))的材料夠了。" }
        static func buildPrice(_ price: MuseumPrice, _ kind: MuseumKind) -> String {
            "\(price.materials) 份\(Museum.material(kind))加 \(Money.grouped(price.tickets)) 張門票，蓋在館裡空的缸位。"
        }
        static func canOpen(_ hall: Int) -> String { "開\(Museum.hall(hall))的材料夠了。" }
        static let allDone = "五個館都蓋滿了。"

        /// entries 是今天再記幾筆就夠；今天湊不滿是 nil。
        static func howMaterials(_ kind: MuseumKind, entries: Int?) -> String {
            let group = EntryMaterials.group(kind, isIncome: false)
            guard let entries else { return "記\(group)的帳會拿到。" }
            return entries == 1 ? "記一筆\(group)就有。" : "今天記\(times(entries))筆\(group)就夠。"
        }
        static let howTickets = "有記帳的日子，隔天就有門票收。"
        static let howToday = "今天記帳就夠。"
        static func howDays(_ days: Int, entries: Int, startsToday: Bool) -> String {
            "每天記\(times(entries))筆，" + (startsToday ? "" : "再") + "\(days) 天就夠。"
        }

        private static func times(_ count: Int) -> String {
            switch count {
            case 1: "一"
            case 2: "兩"
            case 3: "三"
            default: " \(count) "
            }
        }

        // 第一次打開。

        static func firstStep(_ kind: MuseumKind) -> String { "第一步：蓋\(Museum.tank(kind))" }
        static func firstStepNeeds(_ price: MuseumPrice, _ kind: MuseumKind, short: Int) -> String {
            let name = Museum.material(kind)
            return "要 \(price.materials) 份\(name)和 \(Money.grouped(price.tickets)) 張門票。\(name)還差 \(short) 份。"
        }
        static let ticketsEnough = "門票夠了"
    }
}
