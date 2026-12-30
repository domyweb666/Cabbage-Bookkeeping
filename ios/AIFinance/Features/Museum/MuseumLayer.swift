import Foundation

/// 經營水族館開著沒有。水族館的開關（GameLayer）開著就是新的館；
/// 只有舊畫面的測試帶 -oldAquarium，照舊走魚缸、飼料、喊價那一套。
///
/// 畫面跟著設定頁的開關重畫，照 GameLayer 的寫法讀 `@AppStorage(GameLayer.storageKey)`，再問 `MuseumLayer.shows(_:)`。
/// 不是畫面的地方用 `MuseumLayer.isOn`。
enum MuseumLayer {
    /// 從舊水族館換過來、還沒看過「水族館改版了」那一頁。看過就拿掉。不放進存檔，存檔格式不用改。
    static let welcomeKey = "baicai.museum.welcome"

    /// 第一次有開銷（飼料、水電）的說明看過了。跟上面一樣不放進存檔。
    static let costsNoteKey = "baicai.museum.costsNote"

    /// 第一次能請人（開了第 2 館）的說明看過了。
    static let staffNoteKey = "baicai.museum.staffNote"

    static var isOn: Bool { GameLayer.isOn && !AppConfig.current.oldAquarium }

    /// 畫面用：stored 是 `@AppStorage(GameLayer.storageKey)` 讀到的值。
    static func shows(_ stored: Bool) -> Bool { GameLayer.shows(stored) && !AppConfig.current.oldAquarium }
}
