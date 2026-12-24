import Foundation

/// 長期趨勢和年度回顧的句子（.analytics/10）。規矩跟 AnalysisText 一樣：
/// 主詞是錢、分類、月份，不說「你」怎樣，不用百分比、不下評語，禁用字由單元測試掃。
public enum LongViewText {
    // MARK: - 長期趨勢

    public static func trendHeadline(_ report: TrendReport) -> String {
        let all = report.all
        if all.recent == 0, all.previous == 0 { return "這六個月沒有花錢，沒辦法比。" }
        if all.difference == 0 { return "最近三個月跟前三個月一樣多。" }
        return "最近三個月比前三個月\(difference(all.difference))。"
    }

    /// 差最多的是哪一類。每一類都沒差就沒有。
    public static func trendLead(_ report: TrendReport) -> String? {
        guard let lead = report.lead, let category = lead.category else { return nil }
        return "差最多的是\(category.name)，\(difference(lead.difference))。"
    }

    /// 多 NT$5,400、少 NT$4,500、一樣。
    public static func difference(_ amount: Int) -> String {
        if amount == 0 { return "一樣" }
        return "\(amount > 0 ? "多" : "少") \(Money.format(abs(amount)))"
    }

    /// 圖下面三段的月份：1 到 6 月、7 到 9、10 到 12。「月」寫在第一段就好，不然放不下。
    public static func period(_ months: [String], isFirst: Bool) -> String {
        guard let first = months.first, let last = months.last else { return "" }
        let unit = isFirst ? " 月" : ""
        if first == last { return "\(number(first))\(unit)" }
        return "\(number(first)) 到 \(number(last))\(unit)"
    }

    /// 讀螢幕的人聽到的一排：人情，多 NT$5,400。最近三個月 NT$5,400，前三個月 NT$0。
    public static func trendSpoken(_ line: TrendLine, name: String) -> String {
        let recent = "最近三個月 \(Money.format(line.recent))"
        return "\(name)，\(difference(line.difference))。\(recent)，前三個月 \(Money.format(line.previous))。"
    }

    /// 過完的月份不到六個。
    public static func trendNeeds(_ months: Int) -> String {
        "再記滿 \(months) 個月就能比。"
    }

    public static let trendNeedsDetail = "過完的月份有六個，就看得到最近三個月比前三個月多還是少。"

    // MARK: - 年度回顧

    public static func yearTitle(_ year: Int) -> String { "\(year) 年" }

    public static func yearHeadline(_ review: YearReview) -> String {
        let name = yearTitle(review.year) + (review.isCurrent ? "到今天" : "")
        return review.total == 0 ? "\(name)沒有花錢的紀錄。" : "\(name)花了 \(Money.format(review.total))。"
    }

    /// 最多的兩類。沒有支出就沒有。
    public static func yearTop(_ review: YearReview) -> String? {
        guard let first = review.lines.first else { return nil }
        guard review.lines.count > 1 else { return "全部花在\(first.category.name)。" }
        let second = review.lines[1]
        if first.total == second.total {
            return "最多的是\(first.category.name)和\(second.category.name)，一樣多。"
        }
        return "最多的是\(first.category.name)，再來是\(second.category.name)。"
    }

    /// 這一年不是每個月都有紀錄時說明。都有就沒有這一行。
    public static func yearNote(_ review: YearReview) -> String? {
        var parts: [String] = []
        if let start = review.startMonth { parts.append("從 \(Days.shortMonth(of: start))開始記。") }
        if review.missing.count > maxNamedMonths {
            parts.append("有 \(review.missing.count) 個月沒有紀錄。")
        } else if !review.missing.isEmpty {
            parts.append("\(review.missing.map(Days.shortMonth(of:)).joined(separator: "、"))沒有紀錄。")
        }
        return parts.isEmpty ? nil : parts.joined()
    }

    /// 沒有紀錄的月份，超過幾個就不一個一個念。
    private static let maxNamedMonths = 3

    public static func yearRest(_ lines: [YearLine]) -> String {
        "看其他 \(lines.count) 類，共 \(Money.format(lines.reduce(0) { $0 + $1.total }))"
    }

    /// 2027 年的預算。看很久以前的年份時寫今年，因為改了從這個月起算。
    public static func budgetTitle(_ review: YearReview, today: String) -> String {
        "\(yearTitle(max(review.year + 1, LongView.year(of: today))))的預算"
    }

    /// 花最少和最多的月份。有紀錄的月份不夠就沒有。
    public static func yearRange(_ review: YearReview) -> String? {
        guard let low = review.lowest, let high = review.highest else { return nil }
        if low.amount == high.amount { return "有紀錄的每個月都花 \(Money.format(low.amount))。" }
        let name = yearTitle(review.year) + (review.isCurrent ? "過完的月份，" : "")
        let least = "\(name)花最少的是 \(Days.shortMonth(of: low.month))，\(Money.format(low.amount))"
        return "\(least)；最多的是 \(Days.shortMonth(of: high.month))，\(Money.format(high.amount))。"
    }

    /// 還沒有哪一年夠三個月。
    public static func yearNeeds(_ year: Int) -> String {
        "\(yearTitle(year))記滿 \(LongView.minReviewMonths) 個月就有回顧。"
    }

    private static func number(_ month: String) -> String {
        String(Int(month.dropFirst(5).prefix(2)) ?? 0)
    }
}
