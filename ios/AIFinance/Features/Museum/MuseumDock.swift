import FinanceCore
import SwiftUI

/// 館下面那張卡：今天來誰、招牌對不對、收門票或記一筆。
struct MuseumDock: View {
    let state: MuseumState
    let guest: MuseumGuest
    /// 今天記過了（或按過「今天沒花錢」）。
    let hasRecorded: Bool
    /// 昨天沒記帳。
    let hasMissed: Bool
    /// 今天在這一頁收了幾張。
    let collected: Int
    let onStar: () -> Void
    let onCollect: () -> Void
    let onEntry: () -> Void

    private var hits: Bool { MuseumIncome.starHits(guest, state: state) }

    /// 館裡有沒有這種客人想看的缸。
    private var hasWanted: Bool {
        state.sites.contains { tank in tank.map { MuseumIncome.wants(guest, tank: $0) } ?? false }
    }

    var body: some View {
        let hits = self.hits
        let hasWanted = self.hasWanted
        VStack(alignment: .leading, spacing: Gap.group) {
            visitor(hits: hits, hasWanted: hasWanted)
            result(hits: hits, hasWanted: hasWanted)
            RowDivider()
            if let line {
                Text(line)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("museum-tomorrow")
            }
            action
        }
    }

    private func visitor(hits: Bool, hasWanted: Bool) -> some View {
        MuseumSplit {
            MuseumDockTitle(
                title: Words.MuseumHall.coming(guest),
                note: Words.MuseumHall.wants(guest) + (hits || hasWanted ? "" : Words.MuseumHall.noneYet)
            )
            .accessibilityIdentifier("museum-guest")
        } trailing: {
            if hits {
                MuseumTag(Words.MuseumHall.starRight, .good)
            } else if hasWanted {
                Button(action: onStar) { MuseumSoftLabel(title: Words.MuseumHall.changeStar) }
                    .buttonStyle(.press)
                    .accessibilityIdentifier("museum-star")
            }
        }
    }

    @ViewBuilder
    private func result(hits: Bool, hasWanted: Bool) -> some View {
        if hits, let star = state.tank(at: state.star) {
            Text(Words.MuseumHall.bonus(star.kind, MuseumIncome.takings(state, guest: guest).bonus))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.income)
                .fixedSize(horizontal: false, vertical: true)
        } else if hasWanted {
            MuseumTag(Words.MuseumHall.starWrong, .warn)
        }
    }

    /// 有門票等著收時，按鈕自己就說完了，不多寫一行。
    private var line: String? {
        if state.due > 0 { return nil }
        if hasMissed, !hasRecorded { return Words.MuseumHall.missed(tickets: state.tickets) }
        return Words.MuseumHall.tomorrow(
            collected: collected, hasRecorded: hasRecorded,
            tickets: MuseumIncome.takings(state, guest: guest).total
        )
    }

    @ViewBuilder private var action: some View {
        if state.due > 0 {
            Button(action: onCollect) { MuseumMainLabel(title: Words.MuseumHall.collect(state.due)) }
                .buttonStyle(.press)
                .accessibilityIdentifier("museum-collect")
        } else {
            Button(action: onEntry) {
                MuseumMainLabel(
                    title: hasRecorded ? Words.MuseumHall.entryAgain : Words.MuseumHall.entry, isSoft: hasRecorded
                )
            }
            .buttonStyle(.press)
            .accessibilityIdentifier("museum-entry")
        }
    }
}

/// 選招牌、搬家的時候，下面的卡片只剩一句話和取消。
struct MuseumModeDock: View {
    let mode: MuseumMode
    let guest: MuseumGuest
    let onCancel: () -> Void

    var body: some View {
        MuseumSplit {
            MuseumDockTitle(title: title, note: note)
        } trailing: {
            Button(action: onCancel) { MuseumSoftLabel(title: Words.cancel) }
                .buttonStyle(.press)
                .accessibilityIdentifier("museum-cancel")
        }
    }

    private var title: String {
        switch mode {
        case .star: Words.MuseumHall.starTitle
        case .move: Words.MuseumHall.moveTitle
        }
    }

    private var note: String {
        switch mode {
        case .star: Words.Museum.guest(guest) + Words.MuseumHall.wants(guest)
        case .move: Words.MuseumHall.moveNote
        }
    }
}

struct MuseumDockTitle: View {
    let title: String
    let note: String

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            Text(title)
                .font(Typo.headline.font)
                .foregroundStyle(Theme.primaryText)
            Text(note)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

/// 下面那張卡的外殼：白底、圓角、影子。字大到放不下時裡面用捲的，不會蓋掉整個館。
struct MuseumDockCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.padding(Gap.cardPad)
            ScrollView { content.padding(Gap.cardPad) }
        }
        .frame(maxWidth: .infinity)
        .clipShape(.rect(cornerRadius: Theme.Part.hallDockRadius))
        .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Theme.Part.hallDockRadius)))
    }
}
