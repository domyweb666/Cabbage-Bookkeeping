import Foundation

// 掃發票後來加的字：要完整版、只掃到右邊那個、掃不了時的退路。原本的在 Words+Receipt.swift。

extension Words.Invoice {
    /// 付費頁最上面那一句。
    static let needsFull = "掃發票要完整版。"
    /// 鏡頭裡只有右邊那個 QR 碼。
    static let rightCode = "這是右邊的，請掃左邊那個"
    /// 沒相機或相機沒打開時，回記一筆自己打。
    static let manual = "改成自己輸入"
}
