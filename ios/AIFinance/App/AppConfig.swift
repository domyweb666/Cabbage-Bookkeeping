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
    /// 拿到成就時上面滑下的橫幅。畫面測試（資料放記憶體、或帶 -wipeStore）預設不出，
    /// 別的測試的截圖和點擊才不會被它蓋到；要看橫幅帶 -achievementBanner。成就照樣會拿到，只是不滑那一條。
    let achievementBanner: Bool
    /// 更新提示（有新版本、更新後的新功能頁，Packages/UpdateNotice）。畫面測試（資料放記憶體、或帶 -wipeStore）預設整個不掛，
    /// 別的測試才不會被彈出來的視窗蓋到；要看帶 -updateNotice。
    let updateNotice: Bool
    /// 更新提示要不要真的連 App Store 查。畫面測試一律不連，要看提示用設定頁最下面的測試開關。
    let updateCheck: Bool
    /// 假裝上次打開的是哪一版（-lastOpenedVersion 0.1.0），畫面測試驗「更新後第一次打開」用。
    let lastOpenedVersion: String?
    /// 水族館（遊戲層：魚缸、飼料、珍珠）准不准出現。畫面測試（資料放記憶體、或帶 -wipeStore）預設不准，
    /// 別的測試的畫面和截圖才不會多出魚缸；要看帶 -aquarium。准了之後還要看設定頁的開關（GameLayer）。
    let aquarium: Bool
    /// 水族館玩了一個多月的樣子（-aquariumPlayed，要配 -demo 和 -aquarium）：月結、早上揭曉、買造景、深度才走得到。
    let aquariumPlayed: Bool
    /// 畫面測試要不要有稀有色的記帳小魚（-rareFish）。畫面測試（資料放記憶體、或帶 -wipeStore）預設沒有，
    /// 別的測試才不會偶爾多跳一張小卡；帶了才有，而且照日期、分類、金額算，每次跑都一樣（SmallFishRules.isRare）。
    /// 正式版不看這個，一律照那一筆的 id 算。
    let rareFish: Bool
    /// 共用帳本的假資料（-sharedDemo）：多一本跟「小美」一起記的，不連 iCloud。
    let sharedDemo: Bool
    /// 每週喊價的假資料（-bidDemo canBid，七種見 WeeklyBidDemo）：強制用記憶體，水族館也跟著准。
    /// 沒帶 -today 時，今天用那一種自己的日子。跟 -demo 一起帶時，紀錄用這一份，預算和固定支出用 -demo 的。
    let bidDemo: WeeklyBidDemo?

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
        let bidDemo = value(after: "-bidDemo").flatMap(WeeklyBidDemo.init(rawValue:))
        let inMemory = demo != nil || bidDemo != nil || arguments.contains("-memoryStore")
        return AppConfig(
            inMemory: inMemory,
            demo: demo,
            wipe: arguments.contains("-wipeStore"),
            forceDark: arguments.contains("-forceDark"),
            today: value(after: "-today") ?? bidDemo?.today,
            toastSeconds: arguments.contains("-slowToast") ? 60 : 5,
            showsAds: !inMemory || arguments.contains("-showAds"),
            autoEntry: !arguments.contains("-noAutoEntry"),
            achievementBanner: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-achievementBanner"),
            updateNotice: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-updateNotice"),
            updateCheck: !inMemory && !arguments.contains("-wipeStore"),
            lastOpenedVersion: value(after: "-lastOpenedVersion"),
            aquarium: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-aquarium") || bidDemo != nil,
            aquariumPlayed: demo != nil && bidDemo == nil && arguments.contains("-aquariumPlayed"),
            rareFish: arguments.contains("-rareFish"),
            sharedDemo: inMemory && arguments.contains("-sharedDemo"),
            bidDemo: bidDemo
        )
    }()
}
