import Foundation

/// 分析相關的所有句子，編號對應 .analytics/06-08-畫面與文案-暫定.md 的字串表。
/// 主詞一律是錢、分類、這個月，不說「你」怎樣；不用百分比、不下評語。
public enum AnalysisText {
    /// 畫面與字串表都不准出現的字，單元測試會掃。
    public static let forbidden = [
        "只", "才", "僅", "竟然", "！", "應該", "必須", "記得", "別再", "加油", "放棄", "失敗",
        "平均", "%", "超支", "浪費", "節制", "好棒", "達成", "警告",
    ]

    private static func money(_ range: UsualRange) -> String {
        range.low == range.high
            ? Money.format(range.low)
            : "\(Money.format(range.low)) 到 \(Money.grouped(range.high))"
    }

    private static func monthName(_ report: MonthReport) -> String {
        report.isCurrent ? "這個月" : Days.shortMonth(of: report.month)
    }

    // MARK: - 花了多少（A）

    /// A1
    public static func totalTitle(_ report: MonthReport) -> String {
        "\(monthName(report))花了多少"
    }

    /// A2 跟平常比的那一句。
    public static func comparison(_ report: MonthReport) -> String {
        switch report.comparison {
        case .empty:
            return "還沒有花錢的紀錄。"
        case .tooEarly:
            return "這個月剛開始，\(Analysis.compareFromDay) 號再跟平常比。"
        case .gap:
            // 不講斷了幾天。
            return "中間有幾天沒記，先不跟平常比。"
        case .notEnough(let needed):
            return "再記好 \(needed) 個月，就能跟平常比。"
        case .ready(let range):
            let period = report.isCurrent ? "平常到 \(report.throughDay) 號" : "平常一個月"
            let usual = "\(period)是 \(money(range))。"
            if report.routine > range.high {
                return "比平常多 \(Money.format(report.routine - range.high))。\(usual)"
            }
            if report.routine < range.low {
                return "比平常少 \(Money.format(range.low - report.routine))。\(usual)"
            }
            return "跟平常差不多。\(usual)"
        }
    }

    /// A3
    public static func oneOff(_ amount: Int) -> String {
        "有 \(Money.format(amount)) 是偶爾花一次的，比的時候不算。"
    }

    /// A4 預算那一行。
    public static func budget(_ status: BudgetStatus) -> String {
        if let perDay = status.perDay {
            return "預算還剩 \(Money.format(status.left))，一天可以花 \(Money.format(perDay))。"
        }
        if status.spent > status.budget {
            return "預算 \(Money.format(status.budget))，多花了 \(Money.format(status.spent - status.budget))。"
        }
        if status.left < 0 {
            return "預算 \(Money.format(status.budget))，固定要付的錢還差 \(Money.format(-status.left))。"
        }
        return "預算 \(Money.format(status.budget))，剩 \(Money.format(status.left))。"
    }

    /// A6 還能花裡面先扣掉的。
    public static func reserved(_ status: BudgetStatus) -> String? {
        status.reserved > 0 ? "已經先留 \(Money.format(status.reserved)) 給固定要付的錢。" : nil
    }

    /// A7 每年一次的那筆記了，總數跟預算對不起來時說明。
    public static func yearlyPaid(_ status: BudgetStatus) -> String? {
        status.yearlyPaid > 0 ? "有 \(Money.format(status.yearlyPaid)) 一年付一次，分成 12 個月算。" : nil
    }

    /// A8 補一個大概的數字。
    public static let estimateLink = "補一個大概的數字"

    /// A9
    public static func estimateTitle(_ range: DayRange) -> String {
        "\(Days.slash(range.from)) 到 \(Days.slash(range.to)) 大概花了多少"
    }

    /// A5 訂預算畫面上的一行。
    public static func budgetHint(_ range: UsualRange?) -> String {
        guard let range else { return "還看不出平常一個月花多少，可以先不訂。" }
        return "最近 \(range.months) 個月，一個月花 \(money(range))。"
    }

    // MARK: - 花去哪（B）

    /// B1
    public static let categoryTitle = "花在哪一類"

    /// B2 第一行直接講答案：有觀察說觀察，沒有就說最多的是哪一類。
    public static func categoryAnswer(_ report: MonthReport) -> String? {
        if let seen = report.observation {
            let period = report.isCurrent ? "到 \(report.throughDay) 號" : "這個月"
            let usual = report.isCurrent ? "平常這時候" : "平常"
            return "\(seen.category.name)\(period) \(Money.format(seen.amount))，\(usual)是 \(money(seen.usual))。"
        }
        guard let top = report.categories.first else { return nil }
        return "最多的是\(top.category.name)，\(Money.format(top.total))。"
    }

    /// B3
    public static func observationLink(_ observation: SpendingNote) -> String {
        "看這 \(observation.count) 筆\(observation.category.name)"
    }

    /// B4 分類那一列下面的小字。
    public static func usual(_ line: CategoryLine, isCurrent: Bool) -> String? {
        guard let range = line.usual else { return nil }
        return "\(isCurrent ? "平常這時候" : "平常") \(money(range))"
    }

    // MARK: - 最大的幾筆（C）

    /// C1
    public static let biggestTitle = "花最多的三筆"

    /// C2 最大三筆佔了多少。
    public static func biggestAnswer(_ report: MonthReport) -> String {
        let total = report.biggest.reduce(0) { $0 + $1.amount }
        return "\(report.expenseCount) 筆裡，這 \(report.biggest.count) 筆共 \(Money.format(total))。"
    }

    // MARK: - 最近幾個月（D）

    /// D1
    public static let recentTitle = "最近幾個月"

    /// D2
    public static let recentCurrent = "這個月還沒過完"

    /// D3
    public static let recentMissing = "沒有紀錄"

    // MARK: - 月初回顧（E）

    /// E1
    public static func recapTitle(_ report: MonthReport) -> String {
        "看看 \(Days.shortMonth(of: report.month))"
    }

    /// E2 最多三個事實。
    public static func recapFacts(_ report: MonthReport) -> [String] {
        var facts = ["花了 \(Money.format(report.expense))，\(report.expenseCount) 筆。"]
        if let top = report.categories.first {
            facts.append("最多的是\(top.category.name)，\(Money.format(top.total))。")
        }
        if let status = report.budget {
            facts.append(budget(status))
        } else if report.comparison.range != nil {
            facts.append(comparison(report))
        }
        return facts
    }

    // MARK: - 記帳畫面上的一行（F）

    /// F1 記完一筆之後。
    public static func saved(category: TxCategory, amount: Int, monthTotal: Int) -> String {
        category.kind == .expense
            ? "記好了。\(category.name)這個月共 \(Money.format(monthTotal))"
            : "記好了。\(category.name) \(Money.format(amount))"
    }

    /// F3 自動記好固定支出之後。
    public static func posted(_ rows: [(title: String, amount: Int)]) -> String? {
        guard let first = rows.first else { return nil }
        if rows.count == 1 { return "記好了。\(first.title) \(Money.format(first.amount))" }
        return "記好了 \(rows.count) 筆固定要付的錢，共 \(Money.format(rows.reduce(0) { $0 + $1.amount }))"
    }

    /// F4 明細上的小字：這一筆怎麼來的。手動照實記的沒有。
    public static func source(of row: Txn) -> String? {
        if let fixed = row.fixed { return fixed.isYearly ? "每年固定" : "每月固定" }
        return row.estimate == nil ? nil : "大概"
    }

    // MARK: - 固定支出（G）

    /// G1
    public static func schedule(_ schedule: FixedSchedule) -> String {
        switch schedule {
        case .monthly(let day): return "每月 \(day) 號"
        case .yearly(let month, let day): return "每年 \(month) 月 \(day) 日"
        }
    }

    /// G2 每年一次的，每個月先留多少。
    public static func share(_ amount: Int) -> String {
        "每個月先留 \(Money.format(FixedExpense.share(of: amount)))"
    }

    /// G3 下一次記在哪天。
    public static func nextDue(_ day: String) -> String {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return "" }
        return "下一次記在 \(parts[0]) 年 \(parts[1]) 月 \(parts[2]) 日。"
    }

    /// F2 明細頁本月支出旁邊那一句，小工具也用。還有剩講還能花多少，超出就講超出多少。
    /// 以前超出時改顯示預算金額，多米 2026-12-15 說「預算 20,000」看不出已經超出一萬八，改成直接講。
    public static func homeBudget(_ status: BudgetStatus) -> String {
        "\(homeBudgetLabel(status)) \(Money.format(homeBudgetAmount(status)))"
    }

    /// 明細頁把標籤和數字分開排。
    public static func homeBudgetLabel(_ status: BudgetStatus) -> String {
        status.isOver ? "超過" : "還能花"
    }

    /// 還能花多少，或超出多少。都是正的數字。
    public static func homeBudgetAmount(_ status: BudgetStatus) -> Int {
        abs(status.left)
    }
}

// MARK: - 分析頁的看法（H 到 K，2026-11-26）

extension AnalysisText {
    // MARK: 一句話（H）

    /// H1 最上面的結論。可以跟平常比時講比的結果，還不能比就講花了多少。
    public static func headline(_ report: MonthReport) -> String {
        let name = monthName(report)
        guard let range = report.comparison.range else {
            return report.expenseCount == 0 ? "\(name)還沒有花錢的紀錄。" : "\(name)花了 \(Money.format(report.expense))。"
        }
        if report.routine > range.high { return "\(name)比平常多 \(Money.format(report.routine - range.high))。" }
        if report.routine < range.low { return "\(name)比平常少 \(Money.format(range.low - report.routine))。" }
        return "\(name)跟平常差不多。"
    }

    /// H2 結論下面那一行：花了多少、平常是多少；還不能比就說為什麼（A2）。沒有支出就不說。
    public static func headlineDetail(_ report: MonthReport) -> String? {
        switch report.comparison {
        case .empty:
            return nil
        case .ready(let range):
            let period = report.isCurrent ? "平常到 \(report.throughDay) 號" : "平常一個月"
            return "花了 \(Money.format(report.expense))，\(period)是 \(money(range))。"
        default:
            return comparison(report)
        }
    }

    // MARK: 還能花（I）

    /// I1 大字下面那一句。月份過完或沒有剩就改講預算那一句（A4）。
    public static func budgetDays(_ status: BudgetStatus) -> String {
        guard let perDay = status.perDay else { return budget(status) }
        return "剩 \(status.daysLeft) 天，一天可以花 \(Money.format(perDay))。"
    }

    /// I2 進度條下面的小字：預算、花了多少、先留多少。
    public static func budgetDetail(_ status: BudgetStatus) -> String {
        let base = "預算 \(Money.format(status.budget))，花了 \(Money.format(status.spent))"
        return status.reserved > 0
            ? "\(base)，已經先留 \(Money.format(status.reserved)) 給固定要付的錢。"
            : "\(base)。"
    }

    /// I3
    public static let dailyTitle = "每天花多少"

    /// I4 第一行直接講最多的那天。一天都沒花就沒有。
    public static func dailyAnswer(_ daily: DailySpending) -> String? {
        guard let top = daily.top else { return nil }
        return "最多的一天是 \(Days.slash(top.day))，\(Money.format(top.amount))。"
    }

    /// I5 沒畫進去的。
    public static func dailyHidden(_ amount: Int) -> String? {
        amount > 0 ? "固定要付的錢和大概補的沒有畫，共 \(Money.format(amount))。" : nil
    }

    // MARK: 月曆（J）

    /// J1
    public static let calendarTitle = "哪幾天花得多"

    /// J2 圖例兩端。
    public static let calendarLow = "花得少"
    public static let calendarHigh = "花得多"

    /// J3
    public static let weekTitle = "這週跟上週"

    /// J4 這週到今天跟上週同幾天比。
    public static func week(_ comparison: WeekComparison, todayName: String) -> String {
        let head = "這週到週\(todayName) \(Money.format(comparison.thisAmount))"
        let difference = comparison.thisAmount - comparison.lastAmount
        if difference > 0 { return "\(head)，比上週這幾天多 \(Money.format(difference))。" }
        if difference < 0 { return "\(head)，比上週這幾天少 \(Money.format(-difference))。" }
        return "\(head)，跟上週這幾天一樣。"
    }

    /// J5 兩條的標籤。
    public static func weekLabel(_ range: DayRange, isThisWeek: Bool) -> String {
        "\(isThisWeek ? "這週" : "上週") \(Days.slash(range.from)) 到 \(Days.slash(range.to))"
    }

    // MARK: 圓餅（K）

    /// K1 合起來的那一塊。不叫「其他」，免得跟「其他」這個分類搞混。
    public static func restSlice(_ count: Int) -> String {
        "其他 \(count) 類"
    }
}

// MARK: - 預算（L，2026-12-15）

extension AnalysisText {
    /// L1 明細頁總額卡最下面那一行。
    public static func homeBudgetTotal(_ status: BudgetStatus) -> String {
        "預算 \(Money.format(status.budget))"
    }

    /// L2 分類預算那一列右邊：還剩多少，或超出多少。
    public static func categoryBudgetLeft(_ status: CategoryBudgetStatus) -> String {
        status.isOver ? "超過 \(Money.format(-status.left))" : "還剩 \(Money.format(status.left))"
    }

    /// L3 進度條下面的小字。
    public static func categoryBudgetDetail(_ status: CategoryBudgetStatus) -> String {
        "花了 \(Money.format(status.spent))／預算 \(Money.format(status.budget))"
    }

    /// L4 讀螢幕的人聽到的一列：飲食，超出 NT$670，花了 NT$6,670，預算 NT$6,000。
    public static func categoryBudgetSpoken(_ status: CategoryBudgetStatus) -> String {
        let name = status.category.name
        let spent = "花了 \(Money.format(status.spent))"
        return "\(name)，\(categoryBudgetLeft(status))，\(spent)，預算 \(Money.format(status.budget))"
    }

    /// L5 預算視窗每一類名字下面的小字。
    public static func budgetSpent(_ amount: Int) -> String {
        amount > 0 ? "這個月花了 \(Money.format(amount))" : "這個月還沒花"
    }

    /// L6 預算視窗「整個月」沒填，但有填分類時。
    public static func budgetFromCategories(_ sum: Int) -> String {
        "沒寫的話，就用每一類加起來的 \(Money.format(sum))。"
    }

    /// L7 整個月填得比各類加起來少。提醒一句，不擋。
    public static func budgetBelowCategories(sum: Int, over: Int) -> String {
        "每一類加起來 \(Money.format(sum))，比整個月多 \(Money.format(over))。"
    }
}
