// 手錶上的字。短、白話，名字跟手機一樣：記一筆、分類、完整版。
// 「還能花 NT$3,200」那一行是手機寫好送過來的（FinanceCore 的 AnalysisText.homeBudget），不在這裡。
enum WatchWords {
    /// 還沒買完整版。
    static let locked = "在 iPhone 上買完整版，就能用手錶記帳。"
    /// 剛裝好，還沒收到手機送來的資料。
    static let waiting = "先在 iPhone 打開記帳水族館一次。"
    /// 手機的 app 比手錶新很多，手錶讀不懂送來的資料。
    static let needsUpdate = "手錶上的記帳水族館要更新，才能記帳。"
    /// 記下一筆之後停一秒的那一頁。
    static let saved = "記好了"

    /// 記了、還沒傳到手機的筆數。
    static func pending(_ count: Int) -> String { "有 \(count) 筆還沒送到 iPhone" }

    // 給旁白念的（畫面上是圖示）。
    static let next = "下一步"
    static let delete = "刪掉一位"
}
