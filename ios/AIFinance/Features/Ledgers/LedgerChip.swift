import FinanceCore
import SwiftUI

extension Ledger {
    /// 這一本是哪一種：旅行、共用、一般。
    @MainActor
    var symbol: String {
        if isTravel { return "airplane" }
        return SharedLedgers.shared.isShared(id) ? "person.2.fill" : "book.closed.fill"
    }
}

/// 帳本頁月份右邊那一顆：現在是哪一本。點了打開換帳本（LedgerSwitchSheet）。只有一本時也在，從這裡新增。
struct LedgerChip: View {
    @Environment(LedgerModel.self) private var model

    let action: () -> Void

    var body: some View {
        let current = model.currentLedger
        Button(action: action) {
            HStack(spacing: Gap.tight) {
                Image(systemName: current.symbol)
                    .font(Typo.footnote.font)
                    .foregroundStyle(current.color.color)
                Text(current.name)
                    .lineLimit(1)
            }
            .font(Typo.subheadline.font.weight(.medium))
            .foregroundStyle(Theme.primaryText)
            .padding(.horizontal, Gap.group)
            .frame(minHeight: Metric.pickerHeight)
            .background(Theme.card, in: Capsule())
            .frame(minHeight: Metric.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Ledgers.chipSpoken(current.name))
        .accessibilityHint(Words.LedgerDay.switchLedger)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("ledgerChip")
    }
}
