import FinanceCore
import Foundation

// 記一筆的時候，水族館要說的兩件事：記下這一筆離下一個目標還差多少、今天的材料是不是拿滿了。
// 這一筆拿幾份是 nextMuseumGain（LedgerModel+Museum.swift）。

/// 記下這一筆之後，離下一個目標還差幾份材料。0 是這一筆剛好補滿。
enum MuseumEntryGoal: Hashable {
    case build(left: Int)
    /// 開第幾館，0 是淺海館。
    case openHall(Int, left: Int)
}

extension LedgerModel {
    /// 記下這一筆（拿 count 份）之後，離下一個目標還差多少。
    /// 這一類拿的材料用不到、材料本來就夠了、五館都開了是 nil，不多說那一句。
    func museumEntryGoal(after count: Int, category: TxCategory?) -> MuseumEntryGoal? {
        guard count > 0, let category else { return nil }
        switch MuseumGoal.next(museum) {
        case let .build(kind, _, short, _):
            guard short > 0, museumKind(of: category) == kind else { return nil }
            return .build(left: max(0, short - count))
        case let .openHall(hall, short, _):
            // 開新館哪一種材料都收。
            guard short > 0 else { return nil }
            return .openHall(hall, left: max(0, short - count))
        case .done:
            return nil
        }
    }

    /// 今天的材料拿滿了：記到第三筆了，或按過「今天沒花錢」。水族館關著一律不是。
    var isMuseumEntryFull: Bool {
        guard MuseumLayer.isOn, !loadFailed, nextMuseumGain == 0 else { return false }
        guard let current = museum.today, current.day == today else { return false }
        return current.noSpend || current.credited >= MuseumParams.standard.perEntry.count
    }
}
