import FinanceCore
import SwiftUI

// 明細上按住一筆，拖到同一天的別的位置（多米 2026-12-15：「林三我想放到雞腿飯下面」）。
// 順序存在每一筆的 order 裡，算法在 FinanceCore 的 Timeline.moved。

extension LedgerModel {
    /// 把 day 那天的第 source 筆拖到 destination（onMove 給的位置）。沒存成就不動，跳提示。
    func move(in day: String, from source: IndexSet, to destination: Int) {
        guard let from = source.first, let section = sections.first(where: { $0.day == day }) else { return }
        let rows = Timeline.moved(section.items, from: from, to: destination)
        guard !rows.isEmpty else { return }
        guard !loadFailed else {
            fail(Words.Failure.loadToast)
            return
        }
        do {
            try store.save(rows)
        } catch {
            fail(Words.Failure.saveToast)
            return
        }
        let changedRows = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        allTransactions = allTransactions.map { changedRows[$0.id] ?? $0 }
        changed()
        Haptics.selected()
    }
}

extension View {
    /// 用旁白時拖不了，改成「往上移」「往下移」兩個動作。那天只有一筆就不加。
    @ViewBuilder
    func moveActions(_ item: Txn, in section: DaySection, model: LedgerModel) -> some View {
        if section.items.count > 1, let index = section.items.firstIndex(where: { $0.id == item.id }) {
            self
                .accessibilityAction(named: Words.Ledger.moveUp) {
                    guard index > 0 else { return }
                    model.move(in: section.day, from: IndexSet(integer: index), to: index - 1)
                }
                .accessibilityAction(named: Words.Ledger.moveDown) {
                    guard index < section.items.count - 1 else { return }
                    model.move(in: section.day, from: IndexSet(integer: index), to: index + 2)
                }
        } else {
            self
        }
    }
}

extension Words.Ledger {
    static let moveUp = "往上移"
    static let moveDown = "往下移"
}
