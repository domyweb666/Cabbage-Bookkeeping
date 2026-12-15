import FinanceCore
import SwiftUI

// 這個 app 的短名。數值全在 DomyTokens.swift（從 domy-design 1.6.0 整份複製，不手改，要改回 domy-design 改）。
// 畫面檔只用這裡的名字，不寫色碼、字級、間距、圓角、秒數，也不寫 s1、s2 這種刻度名。

typealias Gap = DomyTokens.Layout
typealias Metric = DomyTokens.Size
typealias Typo = DomyTokens.TypeScale

enum Theme {
    // 產品色：梅紫。
    static let background = DomyTheme.plum.canvas
    static let accent = DomyTheme.plum.accent
    /// 放在主色上面的字。
    static let onAccent = DomyTheme.plum.onAccent
    /// 卡片上要跳出來的數字。
    static let accentStrong = DomyTheme.plum.strong
    /// 分頁列選中那格的淡底。
    static let accentSoft = DomyTheme.plum.soft

    // 中性色。
    static let card = DomyTokens.Neutral.surface
    static let primaryText = DomyTokens.Neutral.textPrimary
    static let secondaryText = DomyTokens.Neutral.textSecondary
    static let tertiaryText = DomyTokens.Neutral.textTertiary
    static let disabledText = DomyTokens.Neutral.textDisabled
    static let separator = DomyTokens.Neutral.separator
    static let destructive = DomyTokens.Neutral.destructive

    // 設計系統沒有、這個 app 自己要的顏色。對比用 design/contrast.py 算過。

    /// 收入的數字。
    static let income = Color(domyLight: 0x24785C, domyDark: 0x4CC29B)
    /// 還不能按的主要按鈕底色，字用 secondaryText。
    /// 設計系統的 surfaceMuted 偏米色，在灰白底上看不出是按鈕（多米 2026-11-25 回報過）。
    static let disabled = Color(domyLight: 0xE5E5EA, domyDark: 0x2C2C2E)
    /// 圖上「平常範圍」那一段。
    static let band = Color(domyLight: 0x8E8E93, domyDark: 0x7C7C82)

    /// 分類色塊，照大組配色，前四色跟蒜日子同一組。是哪一類的記號，不代表花多花少。
    static func tint(_ tint: CategoryTint) -> Color {
        switch tint {
        case .food: Color(domyLight: 0xA65F45, domyDark: 0xDB9C84)
        case .transport: Color(domyLight: 0x4B6C8F, domyDark: 0x8FB0D4)
        case .home: Color(domyLight: 0x7A6A3A, domyDark: 0xC2B078)
        case .shopping: Color(domyLight: 0x6F5F8F, domyDark: 0xA99BD0)
        case .other: Color(domyLight: 0x66666D, domyDark: 0xA1A1A8)
        case .income: income
        }
    }

    /// 放在分類色塊上的圖示。
    static let onTint = Color(domyLight: 0xFFFFFF, domyDark: 0x1D1D1F)

    /// 分類色塊的淡色版：常用分類頁「還沒放進記一筆」的方塊底，上面的圖示用 tint(_:)。
    /// 深色模式是同一色相的暗底，圖示用 tint(_:) 的亮版，對比都過 3。
    static func tintSoft(_ tint: CategoryTint) -> Color {
        switch tint {
        case .food: Color(domyLight: 0xF6EAE5, domyDark: 0x3A2620)
        case .transport: Color(domyLight: 0xE7EDF4, domyDark: 0x1E2A38)
        case .home: Color(domyLight: 0xF0EDE2, domyDark: 0x312B1A)
        case .shopping: Color(domyLight: 0xECE9F3, domyDark: 0x2A2539)
        case .other: Color(domyLight: 0xEEEEF0, domyDark: 0x2C2C2E)
        case .income: Color(domyLight: 0xE3F1EB, domyDark: 0x163228)
        }
    }

    /// 分組標題的字，放在底色上。吃喝的色塊色當字只有 4.44，差一點不到 4.5，字的版本壓深一階；其餘跟色塊同色。
    static func tintText(_ tint: CategoryTint) -> Color {
        switch tint {
        case .food: Color(domyLight: 0x9E5A41, domyDark: 0xDB9C84)
        default: Theme.tint(tint)
        }
    }

    static let cardRadius = DomyTokens.Radius.xl
    /// 分類色塊。
    static let badgeRadius = DomyTokens.Radius.md
    static let keyRadius = DomyTokens.Radius.lg
    /// 捲到底的留白。分頁列用 safeAreaInset 放，捲動內容自己會讓位，不用 bottomClear。
    static let pageBottom = DomyTokens.Space.s8

    /// 這個 app 才有的尺寸。
    enum Part {
        /// 分類格（記一筆、固定支出）。多米 2026-12-15 選「乙」：跟常用分類頁同一個樣子，48 的方塊、一格 72 高。
        static let cell: CGFloat = 72
        static let cellIcon: CGFloat = 48
        static let cellIconRadius: CGFloat = 15
        /// 分類格裡圖示和字的距離。
        static let cellGap: CGFloat = 6
        /// 分類格上下兩排的距離，比左右的 8 寬。
        static let cellRowGap: CGFloat = 16
        /// 記一筆的分類一頁放幾格：兩排、一排四格，多的往右滑（多米 2026-12-15）。
        static let cellsPerPage = 8
        /// 一頁兩排的格子高度（還沒量到實際高度前先用）：上內距 16＋72＋排距 16＋72＋下內距 8。
        static let twoRows: CGFloat = 16 + 72 + 16 + 72 + 8
        /// 分頁的小圓點（多米 2026-12-15：要提醒右邊還有）。分類卡兩排加一排圓點，剩下的才給數字鍵盤。
        static let pageDot: CGFloat = 8
        /// 數字鍵的高度（多米 2026-12-15 選「鍵 60」）：位置不夠時最矮縮到觸控下限 44。
        static let key: CGFloat = 60
        /// 分類色塊。
        static let badge: CGFloat = 40
        /// 還沒選分類時的虛線框。
        static let emptyBadge = StrokeStyle(lineWidth: 2, dash: [5, 4])
        /// 鍵盤右邊退格、記下那一欄。
        static let keySide: CGFloat = 96
        /// 導覽列中間的支出／收入切換。
        static let kindPicker: CGFloat = 160
        /// 成就的圖章：成就頁格子裡的、詳情上的大顆、橫幅上的小顆（多米 2026-12-15）。
        static let stamp: CGFloat = 72
        static let stampLarge: CGFloat = 144
        static let stampSmall: CGFloat = 44
        /// 新拿到還沒看過的小紅點。
        static let dot: CGFloat = 8
        /// 常用分類頁的格子（多米 2026-12-15 選 A：圖示格子，放鬆）：48 的方塊、6 的間隔、下面一行小字，一格至少 72 高。
        static let pickTile: CGFloat = 48
        static let pickTileRadius: CGFloat = 15
        static let pickCell: CGFloat = 72
        /// 常用分類頁格子的上下列距，比左右的 8 寬，一列一列分得開。
        static let pickRowGap: CGFloat = 16
        /// 分組標題前面的色點。
        static let groupDot: CGFloat = 10
    }
}

/// 動作代號（準則 3-41、附錄 E）。畫面只從這裡拿動畫；秒數只寫在這裡，每一個都要寫，不寫的話預設是 0.5 秒。
/// 減少動態打開時：縮放不做、數字改淡入淡出、清單增減用 changeReduced、自動捲動直接到位。
enum Motion {
    static let press = Animation.snappy(duration: 0.15)
    static let change = Animation.snappy(duration: 0.25)
    static let changeReduced = Animation.easeInOut(duration: 0.2)
    /// 拿到成就的橫幅從上面滑下來、收回去。減少動態時改用 changeReduced 淡入淡出。
    static let banner = Animation.snappy(duration: 0.35)
    /// 左上選單從左邊滑出來、收回去（主畫面 B，多米 2026-12-15）。秒數照蒜日子側邊欄真機定過的 0.22。
    /// 減少動態時不滑，改淡入淡出，曲線一樣。
    static let sideMenu = Animation.smooth(duration: 0.22)
    static let pressScale: CGFloat = 0.96
    static let pressOpacity: Double = 0.85
}
