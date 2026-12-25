import Foundation

/// 鎖定畫面小工具上的字。畫面只負責排，句子在這裡定，才測得到。
/// figures 是 nil：App 還沒打開過，沒有數字可以給。
public enum WidgetText {
    public static let add = "記一筆"
    /// 還沒有數字時寫的。點下去就是記一筆，所以直接講。
    public static let notStarted = "點一下記一筆"

    /// 時間上面那一行：「還能花 1,234」「超出 500」「本月支出 3,200」。
    public static func inline(_ figures: HomeFigures?) -> String {
        guard let figures else { return notStarted }
        return "\(figures.label) \(Money.grouped(figures.amount))"
    }

    /// 唸給人聽的整句：「還能花 NT$1,234，點一下記一筆」。
    public static func spoken(_ figures: HomeFigures?) -> String {
        guard let figures else { return notStarted }
        return "\(figures.label) \(Money.format(figures.amount))，\(notStarted)"
    }
}
