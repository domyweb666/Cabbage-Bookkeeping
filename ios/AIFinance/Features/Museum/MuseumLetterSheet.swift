import FinanceCore
import SwiftUI

// 一打開先看的那一張：新玩家是「你的水族館，今天開始」，更新前就在玩的人是一則簡短說明。看過就不再出現。
// 看過了記在存檔（MuseumState.introSeen），由 MuseumView 管什麼時候出、按了之後存。

/// 那一張要用的東西，打開那一刻查好帶著走，視窗重畫時不回頭查。
struct MuseumIntroCard: Identifiable, Equatable {
    let kind: MuseumIntro
    /// 館外觀的圖亮了幾塊。
    let lit: Int
    /// 內文，一段一句。
    let lines: [String]

    var id: MuseumIntro { kind }

    init(_ kind: MuseumIntro, state: MuseumState) {
        self.kind = kind
        lit = state.paid
        switch kind {
        case .letter:
            lines = Words.Takeover.letterLines(
                tanks: state.tankCount, fish: state.sites.reduce(0) { $0 + ($1?.fish.count ?? 0) }
            )
        case .veteranNote:
            let params = MuseumParams.standard
            lines = Words.Takeover.noteLines(
                count: params.pieceTickets.count, tanks: params.spec.map(\.tanks).min() ?? 0
            )
        }
    }
}

struct MuseumLetterSheet: View {
    let card: MuseumIntroCard
    let onDone: () -> Void

    private var isLetter: Bool { card.kind == .letter }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Gap.cardPad) {
                MuseumBuildingPicture(lit: card.lit)
                Text(isLetter ? Words.Takeover.letterTitle : Words.Takeover.noteTitle)
                    .font(Typo.title1.font)
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier(isLetter ? "museum-letter-title" : "museum-veteran-title")
                if isLetter { paper } else { points }
            }
            .padding(.horizontal, Gap.screenMargin)
            // 上面留給拉桿。
            .padding(.top, Gap.section)
            .padding(.bottom, Gap.cardPad)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { doneButton }
        .background(Theme.background.ignoresSafeArea())
        .tint(Theme.accent)
        .presentationDetents([.large])
        .presentationDragIndicator(isLetter ? .hidden : .visible)
        // 要按「開始布置」才開始，不能滑掉。說明滑掉也算看過。
        .interactiveDismissDisabled(isLetter)
    }

    /// 開場的話：淡黃底。
    private var paper: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            ForEach(card.lines, id: \.self) { line in
                Text(line)
            }
        }
        .font(Typo.body.font.monospacedDigit())
        .lineSpacing(Typo.body.lineSpacing)
        .foregroundStyle(Theme.onAccentSoft)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, Gap.screenMargin)
        .background(Theme.accentSoft, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-letter-paper")
    }

    /// 舊玩家的說明：一段一句，放在一張卡裡。
    private var points: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            ForEach(card.lines, id: \.self) { line in
                Text(line)
            }
        }
        .font(Typo.body.font.monospacedDigit())
        .lineSpacing(Typo.body.lineSpacing)
        .foregroundStyle(Theme.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("museum-veteran-note")
    }

    private var doneButton: some View {
        Button(action: onDone) {
            ReconcileButtonLabel(title: isLetter ? Words.Takeover.letterGo : Words.Takeover.noteGo)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier(isLetter ? "museum-letter-go" : "museum-veteran-go")
        .padding(.horizontal, Gap.screenMargin)
        .padding(.vertical, Gap.group)
        .background(Theme.background)
    }
}
