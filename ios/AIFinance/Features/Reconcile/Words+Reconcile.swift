import FinanceCore

// 對帳視窗、選單「對帳」那一列的字（白菜水族館第一段，多米 2026-12-20）。
// 注意：在這個 extension 裡寫 Reconcile 指的是 Words.Reconcile，不是 FinanceCore 算對帳的那一個。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 拿銀行的真實餘額跟帳上比 | 對帳 | 核對、結算、盤點 |
// | 真實餘額跟帳上算的差多少 | 差額，少了、多了 | 誤差、短少、溢出 |
// | 差額是 0 | 對上了 | 平衡、吻合 |
// | 記一筆把差額補平 | 補一筆 | 調整、沖銷 |

extension Words {
    enum Reconcile {
        static let title = "錢對不對"
        static let intro = "打開銀行 app，看看還剩多少錢，把數字打在這裡"
        /// 輸入格上面的小標；結果畫面的餘額上面也用這個。
        static let balance = "現在還剩多少錢"
        /// 輸入格還沒填的時候裡面的灰字。
        static let balancePrompt = "打上數字"
        static let expected = "記帳水族館算出來的"
        static let difference = "差多少"
        static let matched = "對上了"

        static func missing(_ amount: Int) -> String { "少了 \(Money.format(amount))" }
        static func extra(_ amount: Int) -> String { "多了 \(Money.format(amount))" }

        /// 差額那一行右邊的字。
        static func differenceValue(_ check: ReconcileCheck) -> String {
            if check.missing > 0 { return missing(check.missing) }
            if check.extra > 0 { return extra(check.extra) }
            return matched
        }

        /// 讀螢幕的人聽到的一行：「差額，少了 NT$340」。
        static func spoken(_ label: String, _ value: String) -> String { "\(label)，\(value)" }

        // 有差額時的那張卡。

        static func missingTitle(_ amount: Int) -> String { "這 \(Money.grouped(amount)) 元可能是忘了記的" }
        static let missingBody = "補一筆「其他」就對上了。"
        static func extraTitle(_ amount: Int) -> String { "多了 \(Money.format(amount))，可能有收到的錢忘了記" }
        static let extraBody = "補一筆「其他收入」就對上了。"
        /// 收掉對帳，打開記一筆，讓人自己把忘記的那筆記回來。
        static let remember = "我想起來了，自己補記"

        // 最下面的主要按鈕。

        static let saveFirst = "記下這個數字"
        static let finish = "對好了"
        static let fixMissing = "補一筆「其他」，對好了"
        static let fixExtra = "補一筆「其他收入」，對好了"

        /// 補差額那一筆的備註。明細上那一列的標題就是這個。
        static let adjustmentNote = "對錢時補的"

        // 完成之後留在視窗裡的結果。

        /// 珍珠那一列上面的小字。
        static let earned = "對完拿到"
        /// 深度那一列：「儲蓄深海」「38% → 39%」。
        static let depth = "儲蓄深海"
        static func depthChange(from before: Int, to after: Int) -> String {
            before == after ? "\(after)%" : "\(before)% → \(after)%"
        }
        static func depthSpoken(from before: Int, to after: Int) -> String {
            before == after ? "\(depth)，\(after)%" : "\(depth)，從 \(before)% 到 \(after)%"
        }
        static let savedFirst = "記下了"
        static let firstNext = "下次打開，就能看錢對不對。"

        static func fixedMissing(_ amount: Int) -> String { "補了一筆「其他」\(Money.format(amount))。" }
        static func fixedExtra(_ amount: Int) -> String { "補了一筆「其他收入」\(Money.format(amount))。" }

        // 選單「對帳」右邊的小字。還沒對過不寫。

        static let menuTodo = "這週還沒對"
        static let menuDone = "這週對過了"
    }
}
