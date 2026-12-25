// 長期趨勢和年度回顧的字。有數字的句子在 FinanceCore/LongViewText.swift。

extension Words {
    enum LongView {
        static let trendTitle = "長期趨勢"
        static let all = "全部"
        static let topLines = "差最多的四類"
        /// 不到四類，或按了「看全部」之後。
        static let allLines = "每一類差多少"
        static let oneOffNote = "一次性的支出沒有算進來。"

        /// 分析頁最下面的入口卡。沒有完整版時標題用 Words.Store.title。
        static let entryTitle = "看一整年"
        static let trendEntry = "最近哪一類變多"
        static func yearEntry(_ year: Int) -> String { "\(year) 年的錢花在哪" }

        /// 讀螢幕的人聽圖表時的兩個方向。
        static let monthAxis = "月份"
        static let amountAxis = "金額"

        static let yearTitle = "年度回顧"
        static let previousYear = "上一年"
        static let nextYear = "下一年"
    }
}
