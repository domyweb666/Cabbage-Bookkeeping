import SwiftUI

/// 手錶上的顏色和尺寸。手錶一律黑底，色值照手機 Theme.swift 的深色那一組抄過來；手機改了這裡要跟著改。
enum WatchTheme {
    /// 數字鍵之間、字和鍵之間。
    static let gap: CGFloat = 3
    /// 鍵盤左右離螢幕邊。
    static let edge: CGFloat = 2
    static let keyRadius: CGFloat = 9
    /// 分類那一列左邊的色塊。
    static let badge: CGFloat = 30
    static let badgeRadius: CGFloat = 8
    static let rowGap: CGFloat = 8
    /// 訊息頁的字和上下的距離。
    static let messageGap: CGFloat = 8
    /// 「記好了」的勾勾。
    static let doneMark: CGFloat = 44
    /// 字太長時最多縮到多小。
    static let amountShrink: CGFloat = 0.5
    static let captionShrink: CGFloat = 0.7
    /// 還不能按的鍵有多淡。
    static let disabledOpacity: Double = 0.35

    /// 「下一步」那一顆的底，跟手機的主要按鈕同一個黃。
    static let accentFill = Color(hex: 0xF7BD2F)
    static let onAccent = Color(hex: 0x2B2006)
    /// 數字鍵的底。
    static let key = Color(hex: 0x2C2C2E)
    /// 放在分類色塊上的圖示。
    static let onTint = Color(hex: 0x1D1D1F)

    /// 分類色塊。name 是手機送來的組別，不認得的用灰色。
    static func tint(_ name: String) -> Color {
        switch name {
        case "food": Color(hex: 0xDB9C84)
        case "transport": Color(hex: 0x8FB0D4)
        case "home": Color(hex: 0xC2B078)
        case "shopping": Color(hex: 0xA99BD0)
        default: Color(hex: 0xA1A1A8)
        }
    }
}

private extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}
