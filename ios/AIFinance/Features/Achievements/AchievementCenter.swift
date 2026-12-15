import FinanceCore
import Foundation
import Observation

/// 成就的狀態和存檔（多米 2026-12-15）。畫面都讀這一份。
/// 存在 UserDefaults，只有代號和日期：拿到的（代號 → 拿到那天）、還沒看過的、匯出過幾次、長按過版本號。
/// 拿到之後不收回：之後刪了紀錄、數字掉回門檻以下也留著。「清除所有資料」才會歸零（Preferences.forget）。
///
/// 什麼時候算：開 app 時算一次，之後紀錄、預算、固定支出、分類、帳本、存錢、今天有一樣變了才再算。
/// 不在畫面重畫時算，資料沒變就不會掃全部紀錄。
@MainActor
@Observable
final class AchievementCenter {
    static let shared = AchievementCenter()

    private enum Key {
        static let unlocked = "baicai.achievements.unlocked"
        static let fresh = "baicai.achievements.fresh"
        static let checked = "baicai.achievements.checked"
        static let exports = "baicai.achievements.exports"
        static let versionCopied = "baicai.achievements.versionCopied"

        static let all = [unlocked, fresh, checked, exports, versionCopied]
    }

    /// 最後一次數到的數字。
    private(set) var snapshot = AchievementSnapshot()
    /// 代號 → 拿到那天（yyyy-MM-dd）。
    private(set) var unlocked: [String: String] = [:]
    /// 拿到了還沒進成就頁看過的（設定頁那一列的小紅點、成就頁格子上的小紅點）。
    private(set) var fresh: Set<String> = []
    /// 等著用橫幅說的。有視窗開著時先放著，好幾個會合成一條。
    private(set) var pending: [Achievement] = []
    /// 有新的要說就加一。橫幅看這個數字變了才動；拿走 pending 不會變。
    private(set) var pendingSerial = 0

    @ObservationIgnored private weak var model: LedgerModel?
    @ObservationIgnored private var watching = false

    private static var defaults: UserDefaults { .standard }

    private init() {
        unlocked = Self.defaults.dictionary(forKey: Key.unlocked) as? [String: String] ?? [:]
        fresh = Set(Self.defaults.stringArray(forKey: Key.fresh) ?? [])
    }

    // MARK: - 給畫面讀的

    /// 拿到幾個。只數這一版認得的代號。
    var unlockedCount: Int {
        Achievement.all.filter { unlocked[$0.id] != nil }.count
    }

    var hasFresh: Bool { !fresh.isEmpty }

    func isUnlocked(_ achievement: Achievement) -> Bool {
        unlocked[achievement.id] != nil
    }

    /// 拿到那天。還沒拿到是 nil。
    func day(_ achievement: Achievement) -> String? {
        unlocked[achievement.id]
    }

    /// 進度環畫多少。拿到了、做過一次就算的、秘密的都不畫。
    func ring(_ achievement: Achievement) -> Double? {
        guard !isUnlocked(achievement) else { return nil }
        return AchievementRules.ring(of: achievement, in: snapshot)
    }

    func progress(_ achievement: Achievement) -> Int {
        AchievementRules.progress(of: achievement, in: snapshot)
    }

    // MARK: - 什麼時候算

    /// 畫面出來時叫一次：先算一次，之後資料變了自己會再算。
    func start(_ model: LedgerModel) {
        self.model = model
        check()
        guard !watching else { return }
        watching = true
        watch(model)
    }

    /// 等資料變。onChange 只會叫一次、而且是在值要變之前叫，所以排到這一輪做完再算，算完重新等下一次。
    /// 一個動作連改好幾個值（例如刪一本帳）也只算一次。
    /// 成就看得到的每一樣都要列在這裡：@Observable 指定成一樣的值不會通知，
    /// 例如新增一本空帳本時 transactions 從 [] 換成 []、不會叫，只看紀錄就等不到「另起一本」。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.allTransactions
            _ = model.transactions
            _ = model.budgets
            _ = model.fixed
            _ = model.ledgerList
            _ = model.savingsGoal
            _ = model.savings
            _ = model.book
            _ = model.today
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                self.check()
                self.watch(model)
            }
        }
    }

    /// 算一次：新拿到的記上今天。資料讀不出來時不算，免得把壞掉的數字當真。
    func check() {
        guard let model, !model.loadFailed else { return }
        let found = model.achievementSnapshot(
            invoices: Self.invoiceCount(),
            exports: Self.defaults.integer(forKey: Key.exports),
            versionCopied: Self.defaults.bool(forKey: Key.versionCopied)
        )
        if found != snapshot { snapshot = found }
        let firstTime = !Self.defaults.bool(forKey: Key.checked)
        if firstTime { Self.defaults.set(true, forKey: Key.checked) }
        let result = AchievementRules.unlocking(found, unlocked: unlocked, on: model.today)
        guard !result.newly.isEmpty else { return }
        unlocked = result.unlocked
        fresh.formUnion(result.newly.map(\.id))
        Self.defaults.set(unlocked, forKey: Key.unlocked)
        Self.defaults.set(Array(fresh), forKey: Key.fresh)
        // 第一次算（剛更新到有成就的這一版）：以前就做到的一次全給，只亮設定頁的小紅點，不滑橫幅。
        guard !firstTime, AppConfig.current.achievementBanner else { return }
        pending += result.newly
        pendingSerial += 1
    }

    // MARK: - App 自己記的動作

    /// 匯出檔做好、分享面板要打開了。
    func recordExport() {
        Self.defaults.set(Self.defaults.integer(forKey: Key.exports) + 1, forKey: Key.exports)
        check()
    }

    /// 長按了設定頁最下面的版本號。
    func recordVersionCopied() {
        guard !Self.defaults.bool(forKey: Key.versionCopied) else { return }
        Self.defaults.set(true, forKey: Key.versionCopied)
        check()
    }

    // MARK: - 橫幅、看過

    /// 橫幅要說了：把等著的全部拿走。
    func takePending() -> [Achievement] {
        let batch = pending
        pending = []
        return batch
    }

    /// 離開成就頁：都看過了，小紅點收掉。
    func markAllSeen() {
        guard !fresh.isEmpty else { return }
        fresh = []
        Self.defaults.removeObject(forKey: Key.fresh)
    }

    /// 清除所有資料（Preferences.forget）：拿到的、看過的、App 自己記的動作都清掉，不出任何提示。
    func forget() {
        for key in Key.all {
            Self.defaults.removeObject(forKey: key)
        }
        unlocked = [:]
        fresh = []
        pending = []
        snapshot = AchievementSnapshot()
    }

    // MARK: - 掃過的發票

    /// 只為了數有幾張。檔名和格式跟 Features/Entry/InvoiceLog.swift 一樣，那邊改了這裡要跟著改。
    private struct InvoiceFile: Decodable {
        struct Entry: Decodable {}

        let invoices: [Entry]
    }

    /// 掃發票記下的張數。資料只放記憶體時（畫面測試）沒有檔案，算 0；讀不到也算 0。
    private static func invoiceCount() -> Int {
        guard !AppConfig.current.inMemory,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
              let data = try? Data(contentsOf: support.appendingPathComponent("invoices.json")),
              let file = try? JSONDecoder().decode(InvoiceFile.self, from: data)
        else { return 0 }
        return file.invoices.count
    }
}
