import SwiftUI

/// 換帳本：帳本頁月份右邊那顆點開的視窗（多米 2026-12-25 介面重新規劃）。
/// 裡面就是設定裡的帳本清單，新增、旅行、一起記都在。點一本就換過去、收起來。
struct LedgerSwitchSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            LedgerListView(title: Words.LedgerDay.switchLedger) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(Words.done) { dismiss() }
                            .accessibilityIdentifier("ledgerSwitchDone")
                    }
                }
        }
        .tint(Theme.accent)
        .presentationDragIndicator(.visible)
    }
}
