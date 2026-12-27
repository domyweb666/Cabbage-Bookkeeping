import FinanceCore
import SwiftUI

// 一打開先看的那一張：新玩家是前館長的信，更新前就在玩的人是一則簡短說明。看過就不再出現。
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
        let params = MuseumParams.standard
        let owed = params.debt.dropFirst(state.paid).reduce(0, +)
        self.kind = kind
        lit = state.paid
        switch kind {
        case .letter:
            let broken = state.sites.count - state.tankCount
            let fish = state.sites.reduce(0) { $0 + ($1?.fish.count ?? 0) }
            // 手上的材料夠修幾個缸，自選的也算。
            let each = state.sites.firstIndex { $0 == nil }
                .flatMap { MuseumRules.buildPrice(at: $0, state: state)?.materials } ?? 0
            lines = Words.Takeover.letterLines(
                broken: broken, fish: fish, owed: owed, mends: each > 0 ? state.materials / each : 0
            )
        case .veteranNote:
            lines = Words.Takeover.noteLines(
                owed: owed, count: params.debt.count, tanks: params.spec.map(\.tanks).min() ?? 0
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
        // 信要按「我來接手」才開始，不能滑掉。說明滑掉也算看過。
        .interactiveDismissDisabled(isLetter)
    }

    /// 信紙：淡黃底，最後右下角署名。
    private var paper: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            Text(Words.Takeover.letterHello)
            ForEach(card.lines, id: \.self) { line in
                Text(line)
            }
            Text(Words.Takeover.letterSign)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, Gap.item)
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
