import FinanceCore
import SwiftUI

/// 欠款卡：館外觀的圖、六塊的標籤、還了幾期、還這一期的按鈕。
/// 只講結果和還差什麼：這一期幾張、還了哪一塊會亮、門票還差幾張。每週開放一期這種規則不攤在畫面上。
struct MuseumDebtCard: View {
    let state: MuseumState
    let debt: MuseumDebt
    let onPay: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            MuseumBuildingPicture(lit: debt.paid)
            MuseumPieceChips(lit: debt.paid)
            head
            if debt.isCleared {
                line(Words.Takeover.debtCleared, id: "museum-debt-cleared")
            } else if let amount = debt.next {
                if debt.open > 0 {
                    due(amount)
                } else {
                    line(Words.Takeover.debtWait(amount), id: "museum-debt-wait")
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 「欠款」和「還了 2／6 期」。字放大到一排放不下就上下排。
    private var head: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
                    title
                    Spacer(minLength: Gap.item)
                    progress
                }
                VStack(alignment: .leading, spacing: Gap.tight) {
                    title
                    progress
                }
            }
            if !debt.isCleared {
                Text(Words.Takeover.debtLeft(debt.left))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("museum-debt-left")
            }
        }
    }

    private var title: some View {
        Text(Words.Takeover.debtTitle)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private var progress: some View {
        Text(Words.Takeover.debtProgress(debt.paid, debt.count))
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .accessibilityIdentifier("museum-debt-progress")
    }

    /// 這一期可以還：幾張、還了哪一塊會亮、按鈕。門票不夠時按鈕改寫還差幾張，不能按。
    private func due(_ amount: Int) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            line(Words.Takeover.debtThis(amount, debt.nextPiece), id: "museum-debt-this")
            Button(action: onPay) {
                MuseumMainLabel(
                    title: debt.canPay ? Words.Takeover.pay(amount) : Words.Takeover.ticketsShort(debt.shortTickets)
                )
            }
            .buttonStyle(.press)
            .disabled(!debt.canPay)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityIdentifier("museum-debt-pay")
            VStack(alignment: .leading, spacing: Gap.tight) {
                // 只認手上的門票，等著收的要先收。
                if !debt.canPay, state.due > 0 {
                    note(Words.Takeover.collectFirst(state.due))
                }
                note(Words.Takeover.debtNoRush)
            }
        }
    }

    private func line(_ text: String, id: String) -> some View {
        Text(text)
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
