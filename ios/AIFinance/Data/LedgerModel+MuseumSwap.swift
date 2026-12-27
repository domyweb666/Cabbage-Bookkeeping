import FinanceCore
import Foundation

// 換材料（2026-12-27 接手水族館）：3 份同一種換 1 份自選，玩家自己按才換。規則在 MuseumRules.swap。

extension LedgerModel {
    /// 拿同一種材料換 1 份自選材料。不夠換、沒存成都回 false，手上的不動。不震動、不跳提示，叫的人自己決定。
    func swapMuseumMaterial(_ kind: MuseumKind) -> Bool {
        updateMuseum { state in MuseumRules.swap(kind, state: &state) }
    }
}
