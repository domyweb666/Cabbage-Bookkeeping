import FinanceCore
import SwiftUI

/// 開館布置：館外觀的圖、六塊的標籤、裝好幾樣、裝下一樣的按鈕。沒有期限，也不講總共還要多少。
struct MuseumSetupCard: View {
    let state: MuseumState
    let setup: MuseumSetup
    let onInstall: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            MuseumBuildingPicture(lit: setup.paid)
            MuseumPieceChips(lit: setup.paid)
            head
            if setup.isCleared {
                line(Words.Takeover.setupDone(setup.count), id: "museum-setup-done")
            } else if let amount = setup.next, let piece = setup.nextPiece {
                nextUp(amount, piece)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 「開館布置」和「裝好 2／6」。字放大到一排放不下就上下排。
    private var head: some View {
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
    }

    private var title: some View {
        Text(Words.Takeover.setupTitle)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private var progress: some View {
        Text(Words.Takeover.setupProgress(setup.paid, setup.count))
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .accessibilityIdentifier("museum-setup-progress")
    }

    /// 下一樣是什麼、要幾張、按鈕。門票不夠時按鈕改寫還差幾張，不能按。
    private func nextUp(_ amount: Int, _ piece: MuseumPiece) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            line(Words.Takeover.setupNext(amount, piece), id: "museum-setup-next")
            Button(action: onInstall) {
                MuseumMainLabel(
                    title: setup.canInstall
                        ? Words.Takeover.install(amount, piece) : Words.Takeover.ticketsShort(setup.shortTickets)
                )
            }
            .buttonStyle(.press)
            .disabled(!setup.canInstall)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .accessibilityIdentifier("museum-setup-go")
            // 只認手上的門票，等著收的要先收。
            if !setup.canInstall, state.due > 0 {
                note(Words.Takeover.collectFirst(state.due))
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
