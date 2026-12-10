import Foundation

/// 分析頁的三種圖，使用者自己選，選了記在手機上（UserDefaults，沒有紀錄內容）。
/// 月曆＝畫布 K3、圓餅是多米 2026-11-26 另外要的。
/// 一句話、還能花兩種 2026-12-10 拿掉：一句話變成分析頁最上面那張卡，還能花搬到主畫面和預算頁。
/// 以前選了那兩種的人讀不懂存的值，會回到長條。
enum AnalysisMode: String, CaseIterable, Identifiable {
    /// 各類花多少的長條圖。多米 2026-12-10 說以前有、怎麼沒了，加回來。
    case bar
    case calendar
    case pie

    /// 存在 UserDefaults 的名字。改了舊的選擇會不見，不要改。
    static let storageKey = "analysisMode"

    /// 第一次打開、讀不懂存的值時用。
    static let standard = AnalysisMode.bar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bar: Words.AnalysisModes.bar
        case .calendar: Words.AnalysisModes.calendar
        case .pie: Words.AnalysisModes.pie
        }
    }

    /// 畫面測試互不影響：資料只放記憶體時，看法也從預設開始（跟 Preferences.forget 一樣的時機）。
    /// 調度者把 storageKey 併進 Preferences.forget() 之後，這段可以拿掉。
    static let forgetWhenTesting: Void = {
        if AppConfig.current.inMemory { UserDefaults.standard.removeObject(forKey: storageKey) }
    }()
}
