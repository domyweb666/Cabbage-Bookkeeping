import FinanceCore
import SwiftUI

// 帳本每天多出來的東西：那天拿到的材料和門票、沒有帳的那一列（多米 2026-12-25 介面重新規劃）。

extension Theme.Part {
    /// 一天的標題右邊的材料、門票圖示。
    static let dayMark: CGFloat = 20
    /// 材料一份畫一個，最多畫幾個。再多就一種畫一個、後面寫數字。
    static let dayMarkLimit = 5
}

/// 那天拿到的材料和門票，一排小圖示。
struct LedgerDayMarks: View {
    let log: MuseumDayLog

    private struct Mark: Identifiable {
        let id: Int
        let kind: MuseumKind?
        let count: Int
    }

    /// 四種材料照固定順序，最後是自選。沒拿到的不列。
    private var marks: [Mark] {
        let kinds: [MuseumKind?] = MuseumKind.allCases.map { Optional($0) } + [nil]
        return kinds.enumerated().compactMap { index, kind in
            let count = kind.map { log.mats[$0] } ?? log.free
            return count > 0 ? Mark(id: index, kind: kind, count: count) : nil
        }
    }

    /// 一份一個。
    private func singles(_ marks: [Mark]) -> [Mark] {
        let kinds: [MuseumKind?] = marks.flatMap { Array(repeating: $0.kind, count: $0.count) }
        return kinds.enumerated().map { Mark(id: $0.offset, kind: $0.element, count: 1) }
    }

    var body: some View {
        let marks = self.marks
        let total = marks.reduce(0) { $0 + $1.count }
        HStack(spacing: Gap.item) {
            if total > 0 {
                HStack(spacing: Gap.tight) {
                    if total <= Theme.Part.dayMarkLimit {
                        ForEach(singles(marks)) { mark in
                            MuseumMaterialIcon(mark.kind, size: Theme.Part.dayMark)
                        }
                    } else {
                        ForEach(marks) { mark in
                            MuseumMaterialIcon(mark.kind, size: Theme.Part.dayMark)
                            number(mark.count)
                        }
                    }
                }
            }
            if log.tickets > 0 {
                HStack(spacing: Gap.tight) {
                    MuseumTicketIcon(size: Theme.Part.dayMark)
                    number(log.tickets)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.LedgerDay.gained(
            marks.map { (name: Words.Museum.material($0.kind), count: $0.count) }, tickets: log.tickets
        ))
    }

    private func number(_ count: Int) -> some View {
        Text(Money.grouped(count))
            .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
    }
}

/// 沒有帳的一天：一列虛線框，左邊日期、右邊「這天沒記，館沒開」。連著好幾天都沒記就合成一列。
/// 按過「今天沒花錢」的多那天拿到的自選材料。
struct LedgerQuietRow: View {
    @Environment(LedgerModel.self) private var model

    let run: LedgerQuietRun

    private var quiet: MuseumQuietDay { run.last }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.item) {
                date
                Spacer(minLength: Gap.item)
                note
                marks.fixedSize(horizontal: true, vertical: false)
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                date
                note
                marks
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Typo.subheadline.font.monospacedDigit())
        .foregroundStyle(Theme.secondaryText)
        .padding(.horizontal, Gap.cardPad)
        .padding(.vertical, Gap.item)
        .frame(minHeight: Metric.touch)
        .overlay {
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(Theme.tertiaryText, style: Theme.Part.emptyBadge)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("ledgerQuiet_\(quiet.day)")
    }

    private var date: some View {
        let label = model.days.sectionLabel(for: quiet.day, today: model.today)
        return Text(
            run.count > 1
                ? Words.LedgerDay.span(from: run.first, to: quiet.day) : "\(label.title) \(label.detail)"
        )
    }

    private var noteText: String {
        if quiet.isNoSpend { return Words.LedgerDay.noSpend }
        return run.count > 1 ? Words.LedgerDay.closedRun(run.count) : Words.LedgerDay.closed
    }

    private var note: some View {
        Text(noteText)
    }

    @ViewBuilder
    private var marks: some View {
        if quiet.isNoSpend, let log = model.museumLog(on: quiet.day) {
            LedgerDayMarks(log: log)
        }
    }
}
