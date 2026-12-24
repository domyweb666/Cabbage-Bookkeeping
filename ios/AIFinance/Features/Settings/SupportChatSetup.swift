import SwiftUI
import VeggieKit

/// 白菜記帳接上支援對話（Features/SupportChat/）的地方：app 代號、官網網址、白菜的顏色和字型。
/// 支援對話那一包不碰白菜的型別，白菜的值都從這裡傳進去
enum SupportChatSetup {
    /// 網址寫錯時是 nil，設定頁就不出現那一列
    static let config = URL(string: "https://domyweb.org").map {
        SupportChatConfig(appSlug: VeggieConfig.baicai.slug, baseURL: $0, appName: VeggieConfig.baicai.name)
    }

    static let style = SupportChatStyle(
        canvas: Theme.background,
        surface: Theme.card,
        surfaceMuted: DomyTokens.Neutral.surfaceMuted,
        separator: Theme.separator,
        fieldBorder: DomyTokens.Neutral.fieldBorder,
        // 這一包的 accent 同時當按鈕的底和字、圖示的顏色，黃色當字看不清楚，所以傳深藍綠；
        // 按鈕上的字跟著傳 onTint（淺色白字、深色深字），不能傳 onAccent（那是放在黃底上的）。
        accent: Theme.accent,
        onAccent: Theme.onTint,
        textPrimary: Theme.primaryText,
        textSecondary: Theme.secondaryText,
        textDisabled: Theme.disabledText,
        destructive: Theme.destructive,
        titleFont: Typo.title2.font,
        bodyFont: Typo.body.font,
        footnoteFont: Typo.footnote.font
    )

    /// 設定頁那一列讀的未讀數
    static let unreadKey = SupportChatUnread.storageKey(appSlug: VeggieConfig.baicai.slug)

    /// App 打開、回到前景時問一次有沒有新回覆；還沒送過訊息就不連網，失敗就算了
    @MainActor
    static func refreshUnread() async {
        guard let config else {
            return
        }
        await SupportChatUnread.refresh(config: config)
    }
}
