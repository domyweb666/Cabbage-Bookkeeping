import FinanceCore
import Foundation

/// 畫面測試用的啟動參數。Debug 版才認，Release 版一律當沒看到。
struct AppConfig {
    /// 資料只放記憶體，關掉就清空（-memoryStore）。外觀和觸覺回饋也從頭開始。
    let inMemory: Bool
    /// 預先放一份假資料（-demo fresh／steady／returning），同時強制用記憶體。
    let demo: DemoData?
    /// 打開時先把手機上的資料庫清空（-wipeStore），給真的存進手機的測試用。
    let wipe: Bool
    /// 強制深色外觀（-forceDark）。
    let forceDark: Bool
    /// 指定今天是哪一天（-today 2026-11-25）。
    let today: String?
    /// 提示條停留秒數，測試時拉長（-slowToast）。
    let toastSeconds: UInt64
    /// 放不放廣告。畫面測試（資料放記憶體）預設不放，截圖才不會跟著廣告變；要看廣告帶 -showAds。
    let showsAds: Bool
    /// 開 app 時自動彈出記一筆。畫面測試要從別頁開始時帶 -noAutoEntry 關掉。
    let autoEntry: Bool
    /// 拿到成就時跳小卡。畫面測試預設不跳，免得蓋住上面的按鈕；要看帶 -achievements。
    let showsAchievements: Bool

    static let current: AppConfig = {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        #else
        let arguments: [String] = []
        #endif
        func value(after name: String) -> String? {
            guard let i = arguments.firstIndex(of: name), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        let demo = value(after: "-demo").flatMap(DemoData.init(rawValue:))
        let inMemory = demo != nil || arguments.contains("-memoryStore")
        return AppConfig(
            inMemory: inMemory,
            demo: demo,
            wipe: arguments.contains("-wipeStore"),
            forceDark: arguments.contains("-forceDark"),
            today: value(after: "-today"),
            toastSeconds: arguments.contains("-slowToast") ? 60 : 5,
            showsAds: !inMemory || arguments.contains("-showAds"),
            autoEntry: !arguments.contains("-noAutoEntry"),
            showsAchievements: !inMemory || arguments.contains("-achievements")
        )
    }()
}
