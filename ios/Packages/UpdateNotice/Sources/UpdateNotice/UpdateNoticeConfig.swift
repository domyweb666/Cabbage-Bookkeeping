import Foundation

// 更新提示模組：
// 1. app 打開時向 App Store 查最新版本（iTunes Lookup API），比現在的新就跳一張可以關掉的提示。
//    同一版只提示一次、每天最多查一次、查不到就什麼都不顯示。
// 2. 更新完第一次打開，顯示「新功能」頁。文字由 app 給，那一版沒寫就不顯示；全新安裝也不顯示。
// 這一包不用 app 自己的型別：bundle id、國家、存檔鍵的前綴、顏色、字型都由外面傳進來。
// 搬到別款 app 的做法見 README.md。

/// 每款 app 一份。
public struct UpdateNoticeConfig: Sendable {
    /// App Store 上的 bundle id，例如 org.domyweb.baicai
    public let bundleID: String
    /// 查哪一國的 App Store，例如 tw
    public let country: String
    /// app 顯示名，提示裡寫「白菜記帳 1.3.0 可以更新了」
    public let appName: String
    /// UserDefaults 鍵的前綴，例如 baicai.updateNotice
    public let keyPrefix: String
    /// 新功能的文字：版本號對幾條短句。那一版沒寫或是空的就不顯示「新功能」頁。
    public let whatsNew: [String: [String]]
    /// 查詢最多等幾秒
    public let timeout: TimeInterval

    public init(
        bundleID: String,
        country: String,
        appName: String,
        keyPrefix: String,
        whatsNew: [String: [String]],
        timeout: TimeInterval = 10
    ) {
        self.bundleID = bundleID
        self.country = country
        self.appName = appName
        self.keyPrefix = keyPrefix
        self.whatsNew = whatsNew
        self.timeout = timeout
    }
}

/// 畫面上的字。搬到別款 app 不用改。
public enum UpdateNoticeText {
    /// 設定頁那一列
    public static let settingsTitle = "新版本提醒"

    public static let promptTitle = "有新版本"
    public static func promptMessage(appName: String, version: String) -> String {
        "\(appName) \(version) 可以更新了"
    }
    public static let goToStore = "去 App Store"
    public static let later = "等一下再說"
    public static let close = "關閉"

    public static let whatsNewTitle = "多了什麼"
    public static func whatsNewVersion(appName: String, version: String) -> String {
        "\(appName) \(version)"
    }
    public static let gotIt = "知道了"

    // 測試開關，只在 Debug 和 TestFlight 版出現
    public static let testSection = "更新提示測試"
    public static let testFooter = "這一區只在測試版出現，App Store 下載的版本看不到。"
    public static let simulateUpdate = "模擬有新版本"
    public static let simulateWhatsNew = "模擬剛更新完"
    public static let clearRecords = "清除更新提示紀錄"
    public static let cleared = "更新提示紀錄清掉了。"
    /// 「模擬剛更新完」而這一版還沒寫新功能文字時用的示範
    public static let sampleLines = [
        "這是示範文字：這一版還沒寫新功能。",
        "發版前在新功能的檔案裡，照版本號加幾條短句，更新後第一次打開就會出現在這裡。",
    ]
}
