import Foundation

// 「更快記一筆」說明頁的字：教人把記一筆放到鎖定畫面、控制中心、動作按鈕。
// 引號裡的是 iPhone 自己畫面上的字，要跟手機上看到的一樣。

extension Words {
    enum QuickEntry {
        static let title = "更快記一筆"
        static let intro = "把「記一筆」放到下面這些地方，不用先找 app，點一下就開始記。"

        static let lockTitle = "鎖定畫面"
        static let lockSteps = [
            "按住鎖定畫面，點「自訂」，再點鎖定畫面。",
            "點時間下面那一排，找「記帳水族館」。",
            "選圓圓的「＋」，或是看得到還能花多少的那一塊。",
        ]
        static let lockNote = "放了數字的話，別人拿起手機也看得到。"

        static let controlTitle = "控制中心"
        static let controlSteps = [
            "從螢幕右上角往下滑，打開控制中心。",
            "按住空白的地方，點「加入控制項目」。",
            "找「記帳水族館」的「記一筆」。",
        ]

        static let actionTitle = "動作按鈕"
        static let actionSteps = [
            "打開手機的「設定」，點「動作按鈕」。",
            "滑到「捷徑」，選「記帳水族館」的「記一筆」。",
            "之後按住那顆按鈕，就會打開記一筆。",
        ]
        static let actionNote = "手機左邊最上面那顆。比較新的 iPhone 才有。"
    }
}
