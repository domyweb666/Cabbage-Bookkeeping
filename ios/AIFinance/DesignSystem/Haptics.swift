import UIKit
import VeggieKit

/// 震動只走這裡，每個函式第一行看設定頁的「觸覺回饋」。表上沒有的事件不震。
///
/// | 事件 | 震動 |
/// |---|---|
/// | 記好、改好一筆，訂好預算，存好分類，存好固定支出 | success |
/// | 沒存成、最後一個分類取消不掉 | error |
/// | 刪除一筆，刪掉分類，刪掉固定支出 | 輕點 |
/// | 選分類、選圖示、勾常用分類（存成了才震） | selection |
/// | 按數字鍵、退格（金額有變才震） | 很輕的一下 |
/// | 記好、改好的那一筆讓這個月從還能花變成超出 | 中等的一下，取代 success |
///
/// 一個動作最多震一次：超出的那一下是換掉 success，不是多加一次。
@MainActor
enum Haptics {
    /// 留著同一個，先叫醒的和真的震的才會是同一個。
    private static let notification = UINotificationFeedbackGenerator()
    /// 數字鍵會連著按，留著同一個，每震完先叫醒下一次。
    private static let key = UIImpactFeedbackGenerator(style: .light)
    private static let over = UIImpactFeedbackGenerator(style: .medium)
    /// 數字鍵比刪除的輕點再輕一點。
    private static let keyIntensity: CGFloat = 0.6

    /// 快要存之前先叫醒，不會震。
    static func prepareSaved() {
        guard VeggieHaptics.isEnabled else { return }
        notification.prepare()
        // 這一筆記下去可能剛好超出預算，兩個都先叫醒。
        over.prepare()
    }

    static func saved() {
        guard VeggieHaptics.isEnabled else { return }
        notification.notificationOccurred(.success)
    }

    /// 記好、改好一筆。wentOver：這一筆讓這個月從還能花變成超出，就換成超出的那一下。
    static func saved(wentOver: Bool) {
        if wentOver {
            overBudget()
        } else {
            saved()
        }
    }

    /// 超出預算的那一下：短短一次，不用警告的連震。
    static func overBudget() {
        guard VeggieHaptics.isEnabled else { return }
        over.impactOccurred()
    }

    /// 數字鍵、退格按下去，金額有變。
    static func keyTapped() {
        guard VeggieHaptics.isEnabled else { return }
        key.impactOccurred(intensity: keyIntensity)
        key.prepare()
    }

    static func failed() {
        guard VeggieHaptics.isEnabled else { return }
        notification.notificationOccurred(.error)
    }

    static func deleted() {
        guard VeggieHaptics.isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func selected() {
        guard VeggieHaptics.isEnabled else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }
}
