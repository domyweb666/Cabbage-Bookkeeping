import FinanceCore
import SwiftUI

/// 館的裝修：欠款還完才出現。三項各做一次，做了客人會變多。
/// 門票不夠時那一顆不能按，價錢照樣寫著。
struct MuseumRefitCard: View {
    let state: MuseumState
    let onRefit: (MuseumRefit) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(Words.Takeover.refitTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, Gap.item)
            ForEach(Array(MuseumRefit.allCases.enumerated()), id: \.element) { index, refit in
                if index > 0 { RowDivider() }
                row(refit)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ refit: MuseumRefit) -> some View {
        let isDone = state.refits.contains(refit)
        let price = MuseumTakeover.refitPrice(refit)
        return MuseumSplit {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.Takeover.refit(refit))
                    .font(Typo.headline.font)
                    .foregroundStyle(Theme.primaryText)
                Text(isDone ? Words.Takeover.refitDoneNote : Words.Takeover.refitNote)
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        } trailing: {
            if isDone {
                MuseumTag(Words.Takeover.refitDone, .good)
                    .accessibilityIdentifier("museum-refit-\(refit.rawValue)-done")
            } else {
                Button {
                    onRefit(refit)
                } label: {
                    MuseumSoftLabel(title: Words.Takeover.refitPrice(price), isPrice: true)
                }
                .buttonStyle(.press)
                .disabled(!MuseumTakeover.canRefit(refit, state: state))
                .accessibilityLabel(Words.Takeover.refitSpoken(refit, price))
                .accessibilityIdentifier("museum-refit-\(refit.rawValue)")
            }
        }
        .padding(.vertical, Gap.group)
    }
}
