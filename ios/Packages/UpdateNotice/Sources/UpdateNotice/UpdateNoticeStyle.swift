#if canImport(UIKit)
import SwiftUI

/// 畫面用的顏色、字型、圓角和按鈕高度，由 app 從自己的設計代號傳進來；這包不寫死色碼和字級。
public struct UpdateNoticeStyle {
    /// 彈出視窗的底色
    public let canvas: Color
    /// 卡片、關閉鈕的底色
    public let surface: Color
    /// 主要按鈕的底色、次要按鈕的字、條列前面的點
    public let accent: Color
    /// 放在主要按鈕上的字
    public let onAccent: Color
    public let textPrimary: Color
    public let textSecondary: Color
    /// 「有新版本」「新功能」
    public let titleFont: Font
    /// 內文、新功能的每一條
    public let bodyFont: Font
    /// 按鈕上的字
    public let buttonFont: Font
    /// 版本那一行小字、關閉鈕的叉
    public let footnoteFont: Font
    /// 新功能那張卡的圓角
    public let cardRadius: CGFloat
    /// 主要按鈕的高度
    public let buttonHeight: CGFloat

    public init(
        canvas: Color,
        surface: Color,
        accent: Color,
        onAccent: Color,
        textPrimary: Color,
        textSecondary: Color,
        titleFont: Font,
        bodyFont: Font,
        buttonFont: Font,
        footnoteFont: Font,
        cardRadius: CGFloat,
        buttonHeight: CGFloat
    ) {
        self.canvas = canvas
        self.surface = surface
        self.accent = accent
        self.onAccent = onAccent
        self.textPrimary = textPrimary
        self.textSecondary = textSecondary
        self.titleFont = titleFont
        self.bodyFont = bodyFont
        self.buttonFont = buttonFont
        self.footnoteFont = footnoteFont
        self.cardRadius = cardRadius
        self.buttonHeight = buttonHeight
    }
}

/// 這包自己的間距與尺寸。數值都落在蔬菜家族的刻度（4／8／12／16／20／24）上，觸控目標 44。
enum UpdateNoticeMetric {
    static let touch: CGFloat = 44
    static let gapXS: CGFloat = 4
    static let gapS: CGFloat = 8
    static let gapM: CGFloat = 12
    static let gapL: CGFloat = 16
    /// 畫面左右邊距
    static let margin: CGFloat = 20
    static let gapXL: CGFloat = 24
    /// 視窗上緣到標題：讓出拖曳的小橫條
    static let sheetTop: CGFloat = 28
    /// 還沒量到內容高度前，「有新版本」視窗先用的高度
    static let promptHeight: CGFloat = 300
    /// 按下去變淡
    static let pressedOpacity: Double = 0.7
    /// app 剛打開先等這麼久再看：開 app 自動彈出的畫面（例如記一筆）要一點時間才出來
    static let settle = Duration.milliseconds(1200)
    /// 有別的視窗開著時，多久再看一次
    static let poll = Duration.milliseconds(400)
}

/// 按下去變淡的按鈕。
struct UpdateNoticePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? UpdateNoticeMetric.pressedOpacity : 1)
    }
}

/// 兩個視窗共用的主要按鈕：整排寬、膠囊形。
struct UpdateNoticePrimaryButton: View {
    let title: String
    let style: UpdateNoticeStyle
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(style.buttonFont)
                .foregroundStyle(style.onAccent)
                .frame(maxWidth: .infinity, minHeight: style.buttonHeight)
                .background(style.accent)
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(UpdateNoticePressStyle())
        .accessibilityIdentifier(identifier)
    }
}
#endif
