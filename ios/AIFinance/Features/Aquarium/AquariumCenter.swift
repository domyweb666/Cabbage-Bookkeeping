import FinanceCore
import Foundation
import Observation

/// 水族館什麼時候算（多米 2026-12-20）。做法照 AchievementCenter：開 app 算一次，
/// 之後紀錄、預算、固定支出、對帳、存錢、今天有一樣變了才再算，不在畫面重畫時算。
/// 進度本身存在 LedgerModel.aquarium；這裡只存「看過哪幾條魚」（UserDefaults，只有代號）。
/// 不跳橫幅、不震動：新遇到的魚只亮選單「水族館」那一列的小紅點。
@MainActor
@Observable
final class AquariumCenter {
    static let shared = AquariumCenter()

    private static let seenKey = "baicai.aquarium.seen"

    /// 最後一次數到的數字。畫面要寫深度從這裡拿。
    private(set) var snapshot = AquariumSnapshot()
    /// 遇到了、還沒進水族館頁看過的魚（代號）。用「遇到的」減掉「看過的」算，
    /// 不管是這裡記的還是圖鑑頁記的都不會漏。
    private(set) var fresh: Set<String> = []

    @ObservationIgnored private var seen: Set<String> = []
    @ObservationIgnored private weak var model: LedgerModel?
    @ObservationIgnored private var watching = false

    private static var defaults: UserDefaults { .standard }

    private init() {
        seen = Set(Self.defaults.stringArray(forKey: Self.seenKey) ?? [])
    }

    var hasFresh: Bool { !fresh.isEmpty }

    // MARK: - 什麼時候算

    /// 主畫面出來時叫一次：先算一次，之後資料變了自己會再算。
    func start(_ model: LedgerModel) {
        self.model = model
        check()
        guard !watching else { return }
        watching = true
        watch(model)
    }

    /// 等資料變。onChange 只會叫一次，而且是在值要變之前叫，所以排到這一輪做完再算，算完重新等下一次。
    /// 這裡不看 model.aquarium：算的時候自己會改它。孵魚、買造景、開缸也不影響算出來的數字。
    /// 只改水族館進度、又會影響數字的動作（月結）做完要自己叫一次 check()。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.allTransactions
            _ = model.budgets
            _ = model.allFixed
            _ = model.allReconciliations
            _ = model.allGoals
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

    /// 算一次：新遇到的魚記上今天、今天有記帳就給飼料、更新深度。
    /// 水族館關著、還沒開始、資料讀不出來都不算。
    func check() {
        guard GameLayer.isOn, let model, !model.loadFailed else { return }
        if model.aquarium.hasStarted {
            let counted = model.countAquarium()
            if counted != snapshot { snapshot = counted }
            model.tickAquarium(counted)
        }
        let unseen = Set(model.aquarium.met.keys).subtracting(seen)
        if unseen != fresh { fresh = unseen }
    }

    // MARK: - 看過了

    /// 離開水族館頁：都看過了，小紅點收掉。
    func markAllSeen() {
        guard let model else { return }
        let met = Set(model.aquarium.met.keys)
        if !met.isSubset(of: seen) {
            seen.formUnion(met)
            Self.defaults.set(Array(seen), forKey: Self.seenKey)
        }
        if !fresh.isEmpty { fresh = [] }
    }

    /// 清除所有資料（Preferences.forget）：看過的也清掉。
    func forget() {
        Self.defaults.removeObject(forKey: Self.seenKey)
        seen = []
        fresh = []
        snapshot = AquariumSnapshot()
    }
}
