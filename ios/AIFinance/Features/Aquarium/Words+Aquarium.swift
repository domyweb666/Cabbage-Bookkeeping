import FinanceCore

// 白菜水族館的字（多米 2026-12-20）。第一段只有設定頁的開關、對帳結果上的珍珠那一列；
// 第二段的水族館頁、調缸接在下面；圖鑑和造景、主畫面那一條、月結、晚上放飼料在各自的 Words+Aquarium 檔。
//
// 詞彙表（補）。文件定好的詞照用，不另外取名字。
// | 東西 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 整個遊戲層 | 水族館 | 魚缸世界、養成 |
// | 對帳、月結拿到的 | 珍珠，幾顆 | 金幣、鑽石、點數 |
// | 有記帳的那天晚上放的 | 飼料，一晚一次 | 食物、能量 |
// | 隔天早上看是誰 | 來過 | 獲得、收集到 |
// | 來滿 5 次 | 住下來 | 孵化、收服 |
// | 一類預算一個的缸 | 日常缸，「飲食缸」 | 預算桶、信封 |
// | 把預算從一類移到另一類 | 調缸 | 轉帳、撥款 |
// | 花到預算 85% 以上、超出 | 水淺了、退潮了 | 警告、爆掉、乾掉 |

extension Words {
    enum Aquarium {
        static let title = "水族館"
        /// 設定頁「一般」那一區下面的一句：關掉會怎樣。
        static let settingsNote = "關掉水族館，還是可以記帳、訂預算、看分析。"
        static let pearls = "珍珠"

        /// 「+5」：這次拿到幾顆、幾份。
        static func gained(_ count: Int) -> String { "+\(count)" }
        /// 讀螢幕的人聽到的：「珍珠，加 5」。
        static func gainedSpoken(_ name: String, _ count: Int) -> String { "\(name)，加 \(count)" }
    }
}

// MARK: - 水族館頁（第二段）

extension Words.Aquarium {
    /// 頁面標題：「12 月的水族館」。month 是「12 月」。
    static func pageTitle(_ month: String) -> String { "\(month)的水族館" }

    /// 最上面那顆膠囊：「本週已對帳 · 珍珠 35」。
    static func status(reconciled: Bool, pearls count: Int) -> String {
        let week = reconciled ? "本週已對帳" : "這週還沒對帳"
        return "\(week) · \(pearls) \(count)"
    }

    static let statusHint = "打開對帳"

    /// 有魚來過、還沒看時，選單那一列讀螢幕多念這一句。
    static let hasNewFish = Words.NightFeed.someoneCame

    // 日常缸。

    static let dailyTitle = "日常缸"
    static let wholeMonth = "這個月"
    static let crowded = "水淺了"
    static let over = "退潮了"
    /// 一個預算都沒訂的那一缸。
    static let noBudget = "訂了預算，缸裡才有水位"

    /// 「飲食缸」；整個月那一缸叫「這個月」。
    static func tankName(_ tank: TankStatus) -> String {
        guard let category = tank.category else { return wholeMonth }
        return category.name + "缸"
    }

    /// 「5,520 / 6,000」
    static func tankFigure(_ tank: TankStatus) -> String {
        "\(Money.grouped(tank.spent)) / \(Money.grouped(tank.budget))"
    }

    /// 缸的小標。水還夠就沒有。
    static func levelTag(_ level: TankStatus.Level) -> String? {
        switch level {
        case .roomy: return nil
        case .crowded: return crowded
        case .over: return over
        }
    }

    /// 讀螢幕的人聽到的一缸：「飲食缸，花了 5,520，預算 6,000，水淺了」。
    static func tankSpoken(_ tank: TankStatus) -> String {
        guard tank.hasBudget else { return "\(tankName(tank))，\(noBudget)" }
        var parts = [
            tankName(tank), "花了 \(Money.grouped(tank.spent))", "預算 \(Money.grouped(tank.budget))",
        ]
        if let tag = levelTag(tank.level) { parts.append(tag) }
        return parts.joined(separator: "，")
    }

    // 固定缸、儲蓄深海。

    static let fixedTitle = "固定缸"
    static let deepTitle = "儲蓄深海"

    /// 還沒有東西可以放的時候。
    static func unavailable(_ tank: SpecialTank) -> String {
        switch tank {
        case .fixed: return "設了固定支出才有固定缸"
        case .deep: return "開始存錢才有儲蓄深海"
        }
    }

    /// 可以打開、還沒打開的時候，說裡面是什麼。
    static func closedNote(_ tank: SpecialTank) -> String {
        switch tank {
        case .fixed: return "固定支出住在這裡，打開就看得到。"
        case .deep: return "存得越多，潛得越深。"
        }
    }

    static func open(_ cost: Int) -> String { "用 \(cost) 顆珍珠打開" }
    static func pearlsShort(_ short: Int) -> String { "還差 \(short) 顆珍珠" }
    static let openFailed = "珍珠沒有少。手機空間可能不夠，清出空間後再按一次。"

    /// 「3 項・房租、保險、音樂」
    static func fixedList(_ names: [String]) -> String {
        "\(names.count) 項・" + names.joined(separator: "、")
    }

    /// 固定缸打開了，但固定支出都停掉了。
    static let fixedEmpty = "現在沒有固定支出"

    static func depth(_ percent: Int) -> String { "\(deepTitle) \(percent)%" }
    static let depthNote = "每次對帳之後更新。"
    /// 深海打開了，但現在沒有在存錢。
    static func depthPaused(_ deepest: Int) -> String { "現在沒有在存錢，最深到過 \(deepest)%。" }

    // MARK: - 調缸

    static let move = "調缸"
    static let moveIntro = "把預算從水多的缸移過去，這就是真的改預算，下個月沿用。"
    static let moveFrom = "從哪一缸"
    static let moveTo = "移到哪一缸"
    static let moveAmount = "移多少"
    static let moveCancel = "先不要"
    static let moveNothing = "這一缸沒有可以移的"

    /// 選缸那一顆給讀螢幕念的：「從哪一缸，娛樂缸」。
    static func movePicked(_ side: String, _ tank: TankStatus) -> String { "\(side)，\(tankName(tank))" }

    /// 「3,000 → 2,200」
    static func moveFigure(_ before: Int, _ after: Int) -> String {
        "\(Money.grouped(before)) → \(Money.grouped(after))"
    }

    /// 「娛樂缸，預算從 3,000 變成 2,200」
    static func moveFigureSpoken(_ tank: TankStatus, _ after: Int) -> String {
        "\(tankName(tank))，預算從 \(Money.grouped(tank.budget)) 變成 \(Money.grouped(after))"
    }

    /// 「移完飲食缸的水剩 19%。這個月還剩 12 天，娛樂缸目前只用了 900。」
    static func moveResult(to: TankStatus, from: TankStatus, daysLeft: Int) -> String {
        let left = daysLeft > 0 ? "這個月還剩 \(daysLeft) 天" : "今天是這個月最後一天"
        // to 是移完之後的樣子。
        let water = to.level == .over ? "還是退潮" : "的水剩 \(to.waterPercent)%"
        // 來源那一缸自己也快花完的時候，不說「只」。
        let used = from.level == .roomy ? "目前只用了" : "目前用了"
        return "移完\(tankName(to))\(water)。\(left)，\(tankName(from))\(used) \(Money.grouped(from.spent))。"
    }

    static func moveTip(count: Int) -> String {
        let rule = "調缸不會讓總預算變多。"
        return count > 0 ? "這個月調過 \(count) 次缸。" + rule : rule
    }

    static func moveConfirm(_ amount: Int) -> String { "移 \(Money.format(amount)) 過去" }
}
