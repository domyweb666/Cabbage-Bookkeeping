import Foundation

/// 水族館（遊戲層）開著沒有。設定頁「一般」那一列的開關，記在手機上，沒存過算開著。
/// 關掉後：選單沒有水族館、主畫面沒有魚缸那一條、不給飼料和珍珠；記帳、預算、分析、對帳都照舊。
///
/// 畫面要怎麼讀（開關一動，畫面要當場跟著變）：
/// ```swift
/// @AppStorage(GameLayer.storageKey) private var aquariumOn = true
/// ...
/// if GameLayer.shows(aquariumOn) { 魚缸那一條 }
/// ```
/// `@AppStorage` 讓畫面跟著開關重畫；`GameLayer.shows(_:)` 再把「這次啟動准不准有水族館」算進去
/// （畫面測試預設不准，帶 -aquarium 才准，見 AppConfig.aquarium）。
///
/// 不是畫面的地方（LedgerModel 給珍珠、給飼料之前）用 `GameLayer.isOn`，每次問都是當下的值。
enum GameLayer {
    static let storageKey = "baicai.aquarium.enabled"

    /// 這次啟動准不准有水族館。不准的時候設定頁連開關那一列都不出現。
    static var allowed: Bool { AppConfig.current.aquarium }

    /// 現在開著沒有：這次啟動准，而且使用者沒關。
    static var isOn: Bool {
        shows(UserDefaults.standard.object(forKey: storageKey) as? Bool ?? true)
    }

    /// 畫面用：stored 是 `@AppStorage(GameLayer.storageKey)` 讀到的值。
    static func shows(_ stored: Bool) -> Bool { allowed && stored }
}
