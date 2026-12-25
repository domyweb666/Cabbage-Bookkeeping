import FinanceCore
import SwiftUI

// 館下面那張卡的外殼，和選招牌、搬家時的樣子。平常的今天卡在 MuseumTodayCard.swift，還沒開的館在 MuseumOpenSheet.swift。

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
        .modifier(MuseumDockShell())
    }
}

/// 只有白底、圓角、影子。今天卡自己管捲動，只用這個。
struct MuseumDockShell: ViewModifier {
    func body(content: Content) -> some View {
        content
            .frame(maxWidth: .infinity)
            .clipShape(.rect(cornerRadius: Theme.Part.hallDockRadius))
            .modifier(MuseumLifted(fill: Theme.card, shape: .rect(cornerRadius: Theme.Part.hallDockRadius)))
    }
}
