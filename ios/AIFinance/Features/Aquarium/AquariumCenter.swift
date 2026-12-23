import FinanceCore
import Foundation
import Observation

/// 水族館什麼時候算（多米 2026-12-20）。做法照 AchievementCenter：開 app 算一次，
/// 之後紀錄、對帳、存錢、今天有一樣變了才再算，不在畫面重畫時算。
/// 進度本身存在 LedgerModel.aquarium。
/// 不跳橫幅、不震動：昨晚有魚來過、還沒看，只亮選單「水族館」那一列的小紅點。
@MainActor
@Observable
final class AquariumCenter {
    static let shared = AquariumCenter()

    /// 最後一次數到的深度。畫面要寫深度從這裡拿。
    private(set) var snapshot = AquariumSnapshot()

    @ObservationIgnored private weak var model: LedgerModel?
    @ObservationIgnored private var watching = false

    private init() {}

    /// 有魚來過、還沒看是誰。經營水族館沒有這件事。
    var hasFresh: Bool { !MuseumLayer.isOn && !(model?.aquarium.guests.isEmpty ?? true) }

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
    /// 這裡不看 model.aquarium：算的時候自己會改它。
    private func watch(_ model: LedgerModel) {
        withObservationTracking {
            _ = model.allTransactions
            _ = model.allReconciliations
            _ = model.allGoals
            _ = model.today
        } onChange: {
            Task { @MainActor [weak self, weak model] in
                guard let self, let model else { return }
                self.check()
                self.watch(model)
            }
        }
    }

    /// 算一次：上次有飼料那晚誰來過、今天有記帳就有飼料、更新深度。
    /// 水族館關著、還沒開始、資料讀不出來都不算。
    /// 經營水族館只做換存檔、換日、補今天的材料，沒開始過的人也從這裡開館。
    func check() {
        guard GameLayer.isOn, let model, !model.loadFailed else { return }
        if MuseumLayer.isOn {
            model.tickMuseum()
            return
        }
        guard model.aquarium.hasStarted else { return }
        let counted = model.countAquarium()
        if counted != snapshot { snapshot = counted }
        model.tickAquarium(counted)
    }

    /// 清除所有資料（Preferences.forget）。
    func forget() {
        snapshot = AquariumSnapshot()
    }
}
