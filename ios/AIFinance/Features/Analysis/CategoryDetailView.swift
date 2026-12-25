import FinanceCore
import SwiftUI

/// 某個月某一類的每一筆，金額大的在前。看哪幾筆下次可以換個做法。
struct CategoryDetailView: View {
    @Environment(LedgerModel.self) private var model
    let pick: CategoryPick

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editing: Txn?

    private var category: TxCategory? { model.book.find(pick.categoryId) }

    var body: some View {
        let rows = model.expenses(month: pick.month, categoryId: pick.categoryId)
        List {
            Section {
                ForEach(rows) { item in
                    Button {
                        editing = item
                    } label: {
                        TxnRow(item: item, dayText: model.title(for: item.occurredOn))
                    }
                    .buttonStyle(.row)
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            model.delete(item)
                        } label: {
                            Label(Words.Ledger.delete, systemImage: "trash")
                        }
                    }
                }
            } header: {
                Text(Words.Analysis.detailHeader(
                    month: pick.month, count: rows.count, total: rows.reduce(0) { $0 + $1.amount }
                ))
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .textCase(nil)
                    .accessibilityIdentifier("categoryDetailHeader")
            }
            .listRowBackground(Theme.card)
        }
        .ledgerList()
        .animation(reduceMotion ? Motion.changeReduced : Motion.change, value: rows)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(category?.name ?? Words.Ledger.otherCategory)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .safeAreaInset(edge: .bottom) {
            ToastSlot().padding(.horizontal, Gap.screenMargin)
        }
        .sheet(item: $editing) { EntrySheet(mode: .edit($0)) }
    }
}

// 訂預算的視窗搬到 Features/Budget/BudgetSheet.swift（2026-12-15，改成可以每一類各訂一個）。
