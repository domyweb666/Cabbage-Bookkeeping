import FinanceCore
import Foundation

// 固定支出到期前提醒的字。通知上的那一句在 FinanceCore 的 FixedReminderPlan.body。

extension Words {
    enum FixedReminder {
        static let title = "到期前提醒"
        static let when = "什麼時候提醒"
        static let note = "那天早上 9 點通知。"
        static let denied = "通知沒開，提醒發不出來。"
        static let openSettings = "去設定打開"
        /// 沒買的人點開關，付費頁最上面的那一句。
        static let needsFull = "到期前提醒要完整版。"

        static func lead(_ lead: FixedReminderLead) -> String {
            switch lead {
            case .oneDay: return "前一天"
            case .threeDays: return "前三天"
            }
        }
    }
}
