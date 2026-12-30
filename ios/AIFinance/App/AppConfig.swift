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
    /// 開 app 時自動彈出記一筆。畫面測試要從別頁開始時帶 -noAutoEntry 關掉。
    let autoEntry: Bool
    /// 拿到成就時上面滑下的橫幅。畫面測試（資料放記憶體、或帶 -wipeStore）預設不出，
    /// 別的測試的截圖和點擊才不會被它蓋到；要看橫幅帶 -achievementBanner。成就照樣會拿到，只是不滑那一條。
    let achievementBanner: Bool
    /// 第一次記某個分類時跳的記帳小魚小卡。畫面測試（資料放記憶體、或帶 -wipeStore）預設不出，
    /// 別的測試才不會被它蓋到；要看帶 -smallFishCard。遇到哪幾種照樣記著。
    let smallFishCard: Bool
    /// 館第一次有開銷（飼料、水電）時跳的說明。畫面測試（資料放記憶體、或帶 -wipeStore）預設不出，
    /// 別的測試才不會被它蓋到；要看帶 -costsNotice。
    let costsNotice: Bool
    /// 館第一次能請人（開了第 2 館）時跳的說明。跟上面一樣，畫面測試預設不出；要看帶 -staffNotice。
    let staffNotice: Bool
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
    /// 共用帳本的假資料裡自己是被邀請的（-sharedDemoGuest bought／free，要配 -sharedDemo）：
    /// 帳本是小美開的，值是小美買了完整版沒。沒帶是 nil，帳本是自己開的。
    let sharedDemoGuest: Bool?
    /// 每週喊價的假資料（-bidDemo canBid，七種見 WeeklyBidDemo）：強制用記憶體，水族館也跟著准。
    /// 沒帶 -today 時，今天用那一種自己的日子。跟 -demo 一起帶時，紀錄用這一份，預算和固定支出用 -demo 的。
    let bidDemo: WeeklyBidDemo?
    /// 水族館照舊走魚缸、飼料、喊價那一套（-oldAquarium），只有舊的畫面測試帶。見 MuseumLayer。
    let oldAquarium: Bool
    /// 經營水族館玩到一半的樣子（-museumDemo start／mid／rich／upgrade，見 MuseumDemo）：
    /// 強制用記憶體，水族館也跟著准。沒帶 -today 時，今天用 MuseumDemo.today。帶了這個就不看 -demo、-bidDemo。
    let museumDemo: MuseumDemo?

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
        let museumDemo = value(after: "-museumDemo").flatMap(MuseumDemo.init(rawValue:))
        let isMuseum = museumDemo != nil
        let demo = isMuseum ? nil : value(after: "-demo").flatMap(DemoData.init(rawValue:))
        let bidDemo = isMuseum ? nil : value(after: "-bidDemo").flatMap(WeeklyBidDemo.init(rawValue:))
        let inMemory = demo != nil || bidDemo != nil || isMuseum || arguments.contains("-memoryStore")
        let demoDay: String? = isMuseum ? MuseumDemo.today : bidDemo?.today
        return AppConfig(
            inMemory: inMemory,
            demo: demo,
            wipe: arguments.contains("-wipeStore"),
            forceDark: arguments.contains("-forceDark"),
            today: value(after: "-today") ?? demoDay,
            toastSeconds: arguments.contains("-slowToast") ? 60 : 5,
            autoEntry: !arguments.contains("-noAutoEntry"),
            achievementBanner: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-achievementBanner"),
            smallFishCard: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-smallFishCard"),
            costsNotice: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-costsNotice"),
            staffNotice: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-staffNotice"),
            updateNotice: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-updateNotice"),
            updateCheck: !inMemory && !arguments.contains("-wipeStore"),
            lastOpenedVersion: value(after: "-lastOpenedVersion"),
            aquarium: (!inMemory && !arguments.contains("-wipeStore"))
                || arguments.contains("-aquarium") || bidDemo != nil || isMuseum,
            aquariumPlayed: demo != nil && bidDemo == nil && arguments.contains("-aquariumPlayed"),
            rareFish: arguments.contains("-rareFish"),
            sharedDemo: inMemory && arguments.contains("-sharedDemo"),
            sharedDemoGuest: value(after: "-sharedDemoGuest").flatMap { ["bought": true, "free": false][$0] },
            bidDemo: bidDemo,
            oldAquarium: arguments.contains("-oldAquarium"),
            museumDemo: museumDemo
        )
    }()
}
