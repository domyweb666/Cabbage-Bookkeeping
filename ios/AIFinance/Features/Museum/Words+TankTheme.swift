// 魚缸主題：看魚頁右上角那顆按鈕打開的小卡。
//
// 詞彙表（補）
// | 東西或動作 | 定下來的名字 | 不叫 |
// |---|---|---|
// | 整個館的魚缸換一種樣子 | 魚缸主題 | 外觀、造型、皮膚 |
// | 沒換主題的樣子 | 原本 | 預設、經典 |

extension Words {
    enum TankTheme {
        static let title = "魚缸主題"
        static let original = "原本"
        static let glow = "夜光"
        /// 小卡最下面那一句。
        static let note = "整個館的魚缸一起換。"
        /// 沒買點了夜光，付費頁最上面多的一句。
        static let needsFull = "夜光魚缸要完整版。"
        /// 讀螢幕：還沒買的那一格。
        static func spokenLocked(_ name: String) -> String { "\(name)，要完整版" }
    }
}
