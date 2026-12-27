import FinanceCore
import SwiftUI

// 這個 app 的短名。數值全在 DomyTokens.swift（從 domy-design 1.6.0 整份複製，不手改，要改回 domy-design 改）。
// 畫面檔只用這裡的名字，不寫色碼、字級、間距、圓角、秒數，也不寫 s1、s2 這種刻度名。

typealias Gap = DomyTokens.Layout
typealias Metric = DomyTokens.Size
typealias Typo = DomyTokens.TypeScale

enum Theme {
    // 產品色：金幣黃配館的深藍綠（多米 2026-12-24 選的，之前是梅紫）。
    // 黃色只當底，不當字色（對白底只有 1.7）；字、圖示、線用深藍綠。
    // 設計系統沒有這組，色值寫在這裡，對比用 design/contrast.py 算過。
    // 底和卡片 2026-12-25 改成淺藍綠一組：深色的卡片比底亮一階（1.34），分得開。小工具用同一份，會跟著變。
    /// 帳本、推進去的頁、彈出視窗的底。
    static let background = Color(domyLight: 0xEAF2F3, domyDark: 0x0C2A30)
    /// 主要按鈕、選中的膠囊的底。上面的字和圖示用 onAccent。
    static let accentFill = Color(domyLight: 0xF7BD2F, domyDark: 0xF7BD2F)
    /// 放在 accentFill 上面的字和圖示。不要放在 accent 上，深藍綠配深色字看不清楚。
    static let onAccent = Color(domyLight: 0x2B2006, domyDark: 0x2B2006)
    /// 文字連結、小圖示、.tint、進度線、外框、分頁小點。不拿來當按鈕的底。
    static let accent = Color(domyLight: 0x17616D, domyDark: 0x6FD3DF)
    /// 卡片上要跳出來的數字。
    static let accentStrong = Color(domyLight: 0x17616D, domyDark: 0x9AD6DE)
    /// 淡底：次要按鈕、提示列、選單現在這一列。上面的字和圖示用 onAccentSoft。
    static let accentSoft = Color(domyLight: 0xFDF0CC, domyDark: 0x225560)
    /// 放在 accentSoft 上面的字和圖示。
    static let onAccentSoft = Color(domyLight: 0x7A5600, domyDark: 0xF2F7F7)
    /// 淡藍綠底：館的今天卡裡拿到的材料、下一個目標。上面的字用 primaryText，連結用 accent。
    static let hallSoft = Color(domyLight: 0xE3EFF1, domyDark: 0x225560)

    // 中性色。設計系統的深色是灰的，放在深藍綠的底上會髒，這幾個自己給值。
    static let card = Color(domyLight: 0xFFFFFF, domyDark: 0x16404A)
    static let primaryText = DomyTokens.Neutral.textPrimary
    static let secondaryText = Color(domyLight: 0x5A6166, domyDark: 0xB4C7CA)
    static let tertiaryText = Color(domyLight: 0xA1A1A6, domyDark: 0x7FA0A6)
    static let disabledText = Color(domyLight: 0x8E8E93, domyDark: 0x7FA0A6)
    static let separator = Color(domyLight: 0xD3DFE1, domyDark: 0x2B5A65)
    /// 輸入框的外框。
    static let fieldBorder = Color(domyLight: 0xC5D3D6, domyDark: 0x7FA0A6)
    static let destructive = Color(domyLight: 0xC4372C, domyDark: 0xFF8A7E)

    // 設計系統沒有、這個 app 自己要的顏色。對比用 design/contrast.py 算過。

    /// 收入的數字。
    static let income = Color(domyLight: 0x24785C, domyDark: 0x6ED8B4)
    /// 還不能按的主要按鈕底色，字用 secondaryText。
    /// 設計系統的 surfaceMuted 偏米色，在淺色的底上看不出是按鈕（多米 2026-11-25 回報過）。
    static let disabled = Color(domyLight: 0xD5E6E8, domyDark: 0x24505B)
    /// 圖上「平常範圍」那一段。
    static let band = Color(domyLight: 0x8E8E93, domyDark: 0x8FA8AD)
    /// 月曆花得最少的那一階：格子上的字是 primaryText，要壓得住，所以比 tertiaryText 暗。
    static let heatLow = Color(domyLight: 0xA1A1A6, domyDark: 0x4C747C)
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
    /// 深色模式是卡片加兩成的分類色，圖示用 tint(_:) 的亮版，對比都過 3。收入那個上面還會放字，只加一成五。
    static func tintSoft(_ tint: CategoryTint) -> Color {
        switch tint {
        case .food: Color(domyLight: 0xF6EAE5, domyDark: 0x3D5256)
        case .transport: Color(domyLight: 0xE7EDF4, domyDark: 0x2E5666)
        case .home: Color(domyLight: 0xF0EDE2, domyDark: 0x385653)
        case .shopping: Color(domyLight: 0xECE9F3, domyDark: 0x335265)
        case .other: Color(domyLight: 0xEEEEF0, domyDark: 0x32535D)
        case .income: Color(domyLight: 0xE3F1EB, domyDark: 0x23575A)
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
        static let twoRows: CGFloat = 16 + 72 + 16 + 72 + 20
        /// 記一筆分類第二排的字到頁數圓點。原本 8，截圖上只剩三四點，太擠（2026-12-27）。
        static let dotsGap: CGFloat = 20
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

// MARK: - 水族館（白菜水族館第二段，多米 2026-12-20）

/// 水族館的顏色都在這裡。對比用 design/contrast.py 的算法算過，值寫在旁邊。
extension Theme {
    /// 缸裡的水。淺色是淡水色、深色是暗的水色：小魚用分類色（Theme.tint），五個分類色在上面都過 3。
    static let tankWater = Color(domyLight: 0xB4DDE5, domyDark: 0x0F3440)
    /// 水面上面空的那一段。
    static let tankAir = Color(domyLight: 0xEFF5F7, domyDark: 0x225560)
    /// 水面那條線：水和空的那一段顏色接近，靠這條線看得出水位在哪。對空的那一段過 3。
    static let tankSurface = Color(domyLight: 0x3B8595, domyDark: 0x7CC0CE)
    /// 「水淺了」「退潮了」小標的底和字。淡橘，不用紅。字對底淺色 5.6、深色 6.7。
    static let crowdSoft = Color(domyLight: 0xFCEBDD, domyDark: 0x3D2A18)
    static let crowdText = Color(domyLight: 0x9C4A08, domyDark: 0xF2A65A)
    /// 儲蓄深海那張卡：不管淺色深色都是深海的顏色。
    static let deepSea = Color(domyLight: 0x13374A, domyDark: 0x10303F)
    /// 深海卡上的大字（12.5）、小字（8.2）、進度條（7.2）。
    static let onDeepSea = Color(domyLight: 0xFFFFFF, domyDark: 0xF5F5F7)
    static let onDeepSeaSoft = Color(domyLight: 0xB9D6E2, domyDark: 0xB9D6E2)
    static let deepSeaBar = Color(domyLight: 0x7FD1E6, domyDark: 0x7FD1E6)
    /// 進度條還沒走到的那一段。
    static let deepSeaTrack = Color(domyLight: 0x2C5569, domyDark: 0x2C5569)

    /// 魚和造景身上的顏色（AquariumLooks.swift 的造型表用）。是圖案，不帶意思。
    /// 會畫在水裡、白卡片和深色卡片上，兩種外觀各給一個。
    enum Aqua {
        static let orange = Color(domyLight: 0xE9782F, domyDark: 0xF0904E)
        static let yellow = Color(domyLight: 0xE5B52E, domyDark: 0xF0C850)
        static let coral = Color(domyLight: 0xD9604F, domyDark: 0xEA7B6B)
        static let pink = Color(domyLight: 0xDB7C9D, domyDark: 0xE899B4)
        static let purple = Color(domyLight: 0x8463B5, domyDark: 0xA98BD6)
        static let blue = Color(domyLight: 0x2F6FC1, domyDark: 0x5B97E0)
        static let sky = Color(domyLight: 0x5AA3D8, domyDark: 0x7DBDEB)
        static let navy = Color(domyLight: 0x34497A, domyDark: 0x7087C4)
        static let teal = Color(domyLight: 0x2A9286, domyDark: 0x4DB8AA)
        static let green = Color(domyLight: 0x4A8C4F, domyDark: 0x6DB272)
        static let kelp = Color(domyLight: 0x5F7332, domyDark: 0x8FA657)
        static let lime = Color(domyLight: 0x86AE4C, domyDark: 0xA3CB69)
        static let sand = Color(domyLight: 0xCDA56B, domyDark: 0xDDB982)
        static let brown = Color(domyLight: 0x7D5738, domyDark: 0xA97E5A)
        static let stone = Color(domyLight: 0x84898F, domyDark: 0xA3A8AE)
        static let silver = Color(domyLight: 0x9DB0BE, domyDark: 0xB9CAD6)
        static let glow = Color(domyLight: 0xF6D75A, domyDark: 0xFBE27A)
        static let pale = Color(domyLight: 0xF7F3EA, domyDark: 0xF7F3EA)
        static let ink = Color(domyLight: 0x25262B, domyDark: 0x25262B)
    }
}

extension Theme.Part {
    /// 水族館頁一缸的高。TankView 自己不定高，由外面給。
    static let tankHeight: CGFloat = 96
    /// 調缸視窗上的缸比較高，水位動起來看得清楚。
    static let tankTall: CGFloat = 168
    /// 水面那條線。
    static let tankSurfaceLine: CGFloat = 2
    /// 水淺了、退潮的缸，卡片外面那一圈。
    static let tankRing: CGFloat = 2
    /// 記一筆一條的小魚：一顆小膠囊。
    static let tankFishWidth: CGFloat = 16
    static let tankFishHeight: CGFloat = 8
    /// 住下來的魚、缸底造景的大小。
    /// 像素圖一格 32 顆，畫成 32 點，一顆像素剛好是整數倍，不會有的粗有的細。
    static let tankResident: CGFloat = 32
    static let tankDecor: CGFloat = 32
    /// 水很淺時，魚至少有這麼高的地方待著，不會擠成一條線。
    static let tankSwimMin: CGFloat = 36
    /// 花超過了、水退光的時候，缸底還留這麼高的一灘給小魚。
    static let tankEbb: CGFloat = 20
    /// 缸裡只有小魚時，留這麼高就夠。
    static let tankSwimShallow: CGFloat = 24
    /// 魚慢慢左右游，往兩邊各游這麼遠。
    static let tankDrift: CGFloat = 5
    /// 儲蓄深海的進度條。
    static let deepSeaBarHeight: CGFloat = 8
}

extension Motion {
    /// 缸裡的魚慢慢游過去、游回來，一直重複。減少動態時不游。
    static let swim = Animation.easeInOut(duration: 3.6).repeatForever(autoreverses: true)
    /// 每一條晚一點點開始，才不會整缸一起動。
    static let swimStagger: Double = 0.4
}

// MARK: - 水族館地圖（往下潛的海，多米 2026-12-22）

/// 地圖是一張畫，淺色深色都同一組顏色（像素圖本身不會跟著變）。
/// 海水和沙的顏色要跟 design/aquarium/make_map_assets.py 的圖接得起來：
/// Map-Wave 最下面一列是 mapSea，Map-Sand 最下面一列是 mapSand。
/// 地圖上的字不直接寫在海上：淺的地方寫在白色小牌子上，深海用 onDeepSea。
extension Theme {
    /// 海面上面的天空。
    static let mapSky = Color(domyLight: 0xDDF2FA, domyDark: 0xDDF2FA)
    /// 海面下第一段的海水。
    static let mapSea = Color(domyLight: 0x6CCBDC, domyDark: 0x6CCBDC)
    /// 日常缸下面、固定缸那一段。
    static let mapSeaMid = Color(domyLight: 0x3F9FC4, domyDark: 0x3F9FC4)
    /// 固定缸下面，往深海接過去。
    static let mapSeaLow = Color(domyLight: 0x1F5F85, domyDark: 0x1F5F85)
    /// 還沒潛到的地方、海的最底下。
    static let mapAbyss = Color(domyLight: 0x081A26, domyDark: 0x081A26)
    /// 沙。
    static let mapSand = Color(domyLight: 0xF1DCA6, domyDark: 0xF1DCA6)
    /// 玻璃缸的粗外框。
    static let mapFrame = Color(domyLight: 0x26303A, domyDark: 0x26303A)
    /// 還不知道是誰的魚影。深色模式卡片和缸都是深的，影子換成亮的才看得到。
    static let fishShadow = Color(domyLight: 0x26303A, domyDark: 0x8FA3B3)
}
