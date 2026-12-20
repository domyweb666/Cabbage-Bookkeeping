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
    /// 超出預算的那條線（多米 2026-12-20 手感「溫和的水位線」：超出不變紅，轉淡橘）。是圖形，對卡片過 3。
    static let overBudget = Color(domyLight: 0xD9772B, domyDark: 0xF2A65A)
    /// 超出多少的數字。字對卡片要過 4.5，淺色比線深一階；深色跟線同一色。
    static let overBudgetText = Color(domyLight: 0xB5590F, domyDark: 0xF2A65A)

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

    // 手感（docs/handoff/gamified-changes.md「手感」一節，2026-12-20）。秒數和幅度都是起始值，還沒在真機定過。
    // 這幾個都只是過場：資料在動作那一刻就存好，動畫期間不擋點擊。減少動態時怎麼辦寫在每一格。

    /// 點鈔鍵盤：新按的數字從右邊滑進來。減少動態時不滑，直接換。
    static let keyIn = Animation.snappy(duration: 0.15)
    /// 分類糖果鍵：按下去用 press，放開用這個，彈一點點回來。減少動態時不壓扁，只變淡。
    static let candyBack = Animation.bouncy(duration: 0.3)
    /// 分類糖果鍵壓扁時的高和寬（倍數）。
    static let candyFlat: CGFloat = 0.9
    static let candyWide: CGFloat = 1.04
    /// 記一筆的視窗收掉大約要多久（秒）。記下那一刻明細被視窗蓋著，
    /// 掉進今天、還能花的數字滾、水位線晃都等這麼久才開始，不然看不到。
    static let afterSheet: Double = 0.3
    /// 掉進今天：剛記下的那一列從下面升上來落定。減少動態時不做，直接在位置上。
    static let drop = Animation.bouncy(duration: 0.4).delay(afterSheet)
    /// 掉進今天的那一列從下面多遠的地方升上來。
    static let dropRise: CGFloat = 20
    /// 記下幾秒內才算「剛記下」。那一列捲出去再捲回來不會又掉一次。
    static let dropWindow: Double = 2
    /// 記下之後，明細上的數字等視窗收掉才滾。減少動態時不等，淡入淡出。
    static let changeAfterSheet = Animation.snappy(duration: 0.25).delay(afterSheet)
    /// 溫和的水位線：超出預算那一下，用掉多少的那條線輕輕晃兩下停住。減少動態時不晃，只換顏色。
    static let slosh = Animation.easeOut(duration: 0.6).delay(afterSheet)
    /// 水位線晃的時候最多斜幾度、來回幾下。
    static let sloshDegrees: Double = 0.9
    static let sloshSwings: Double = 2
    /// 揉掉紙條：左滑刪掉的那一列縮成一團淡掉，揉完清單才把它拿掉（crumpleSeconds 跟這裡的秒數要一樣）。
    /// 減少動態時不揉，直接拿掉。
    static let crumple = Animation.snappy(duration: 0.25)
    static let crumpleSeconds: Double = 0.25
    /// 揉成一團時縮到多小、轉幾度。
    static let crumpleScale: CGFloat = 0.2
    static let crumpleDegrees: Double = -8
}
