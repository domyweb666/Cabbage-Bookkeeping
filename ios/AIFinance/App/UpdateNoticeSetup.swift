import SwiftUI
import UpdateNotice
import VeggieKit

/// 白菜記帳接上更新提示（Packages/UpdateNotice）的地方：bundle id、國家、存檔鍵的前綴、白菜的顏色和字型。
/// 那一包不碰白菜的型別，白菜的值都從這裡傳進去。每一版的新功能文字在 WhatsNew.swift。
enum UpdateNoticeSetup {
    static let keyPrefix = "baicai.updateNotice"

    static let config = UpdateNoticeConfig(
        bundleID: "org.domyweb.baicai",
        country: "tw",
        appName: VeggieConfig.baicai.name,
        keyPrefix: keyPrefix,
        whatsNew: notes
    )

    /// 每一版的新功能文字（WhatsNew.swift）。
    /// 畫面測試驗「更新後第一次打開」（-lastOpenedVersion）而這一版還沒寫文字時，放示範文字，測試不用每次發版跟著改。
    private static var notes: [String: [String]] {
        var notes = WhatsNew.notes
        let current = UpdateNoticeEnvironment.currentVersion
        if AppConfig.current.lastOpenedVersion != nil, UpdateNoticeLogic.notes(for: current, in: notes) == nil {
            notes[current] = UpdateNoticeText.sampleLines
        }
        return notes
    }

    static let style = UpdateNoticeStyle(
        canvas: Theme.background,
        surface: Theme.card,
        // 這一包的 accent 同時當按鈕的底和字、圖示的顏色，黃色當字看不清楚，所以傳深藍綠；
        // 按鈕上的字跟著傳 onTint（淺色白字、深色深字），不能傳 onAccent（那是放在黃底上的）。
        accent: Theme.accent,
        onAccent: Theme.onTint,
        textPrimary: Theme.primaryText,
        textSecondary: Theme.secondaryText,
        titleFont: Typo.title2.font,
        bodyFont: Typo.body.font,
        buttonFont: Typo.headline.font,
        footnoteFont: Typo.footnote.font,
        cardRadius: Theme.cardRadius,
        buttonHeight: Metric.button
    )

    /// 設定頁「產品更新」開關讀寫的鍵。沒存過算開著。
    static let enabledKey = UpdateNoticeStore.enabledKey(prefix: keyPrefix)

    /// 整個 app 共用的一份。畫面測試不連 App Store（AppConfig.updateCheck）。
    @MainActor static let center = UpdateNoticeCenter(config: config, checksOnline: AppConfig.current.updateCheck)

    /// 測試開關要不要出現：Debug 版和 TestFlight 版才有，App Store 下載的看不到。
    /// TestFlight 用收據檔名判斷（sandboxReceipt）。
    static var showsTestTools: Bool {
        #if DEBUG
        return true
        #else
        return UpdateNoticeEnvironment.isTestFlight
        #endif
    }
}

extension View {
    /// 掛在主畫面最外層：開 app 時決定要不要顯示新功能頁、查有沒有新版本，等沒有別的視窗開著才升起來。
    /// hasExistingData 只在主畫面出來那一下問一次，用來分出全新安裝和舊版更新上來的人。
    @ViewBuilder
    func updateNotices(hasExistingData: @escaping () -> Bool) -> some View {
        if AppConfig.current.updateNotice {
            updateNoticeHost(UpdateNoticeSetup.center, style: UpdateNoticeSetup.style, hasExistingData: hasExistingData)
        } else {
            self
        }
    }
}
