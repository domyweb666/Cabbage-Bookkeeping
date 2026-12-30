import Foundation
import VeggieKit

/// 外觀和觸覺回饋由 VeggieKit 存在 UserDefaults，目前在哪一本帳也存這裡。沒有紀錄內容。
@MainActor
enum Preferences {
    private static let ledgerKey = "baicai.currentLedger"

    /// 上次停在哪一本帳。沒存過是 nil，由 LedgerModel 用「我的帳本」。
    static var currentLedger: UUID? {
        get { UserDefaults.standard.string(forKey: ledgerKey).flatMap(UUID.init(uuidString:)) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: ledgerKey) }
    }

    /// 回到第一次打開的樣子。
    static func reset() {
        forget()
        // 手錶收件匣和魚缸主題在記憶體裡也有一份，一起回到空的。
        WatchLink.shared.forgetInbox()
        TankThemeChoice.shared.pick(.original)
        Appearance.system.apply()
    }

    /// 畫面還沒出來時用，不碰視窗。
    static func forget() {
        UserDefaults.standard.removeObject(forKey: Appearance.storageKey)
        UserDefaults.standard.removeObject(forKey: VeggieHaptics.storageKey)
        UserDefaults.standard.removeObject(forKey: ledgerKey)
        UserDefaults.standard.removeObject(forKey: AnalysisMode.storageKey)
        UserDefaults.standard.removeObject(forKey: ContinuousEntry.storageKey)
        // 固定支出哪幾項開了到期前提醒。
        UserDefaults.standard.removeObject(forKey: FixedReminderStore.storageKey)
        // 手錶送來還沒記的帳、記過的編號。
        UserDefaults.standard.removeObject(forKey: WatchInboxStore.storageKey)
        // 魚缸主題回到原本那一種。
        UserDefaults.standard.removeObject(forKey: TankThemeChoice.memoryKey)
        // 水族館的開關回到開著。
        UserDefaults.standard.removeObject(forKey: GameLayer.storageKey)
        // 成就拿到的、看過的、匯出過幾次也一起清（多米 2026-12-15）：清除所有資料之後成就歸零。
        AchievementCenter.shared.forget()
        // 水位換方向的說明看過沒有也清掉。
        UserDefaults.standard.removeObject(forKey: WaterNote.storageKey)
        // 「水族館改版了」那一頁看過沒有也清掉。
        UserDefaults.standard.removeObject(forKey: MuseumLayer.welcomeKey)
        // 第一次有開銷的說明也是。
        UserDefaults.standard.removeObject(forKey: MuseumLayer.costsNoteKey)
        UserDefaults.standard.removeObject(forKey: MuseumLayer.staffNoteKey)
        // 水族館數到的深度也清掉（進度本身跟紀錄一起清）。
        AquariumCenter.shared.forget()
        // 遇到過哪幾種記帳小魚、看過哪幾張小卡也清掉。
        SmallFishDex.shared.forget()
        // 「產品更新」開關回到開著，查詢和提示的紀錄也清掉。
        UpdateNoticeSetup.center.reset()
    }
}
