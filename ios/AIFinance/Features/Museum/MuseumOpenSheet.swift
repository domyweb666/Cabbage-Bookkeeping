import FinanceCore
import SwiftUI

/// 選到還沒開的館：下面那張卡寫要幾星、要幾張門票、現在有多少，夠了就在這裡開。
/// 開館不收材料，看星等和門票（接手水族館，多米 2026-12-27）。
struct MuseumOpenCard: View {
    let state: MuseumState
    let onOpen: () -> Void

    var body: some View {
        if let price = MuseumRules.nextHallPrice(state), let wanted = MuseumRules.nextHallStars(state) {
            let stars = MuseumTakeover.stars(state)
            // 字大到放不下時上面用捲的，按鈕固定在下面，一定看得到。
            ViewThatFits(in: .vertical) {
                VStack(spacing: Gap.group) {
                    card(price, stars: stars, wanted: wanted)
                    openButton(price, stars: stars, wanted: wanted)
                }
                VStack(spacing: Gap.group) {
                    ScrollView { card(price, stars: stars, wanted: wanted) }
                    openButton(price, stars: stars, wanted: wanted)
                }
            }
            .padding(Gap.cardPad)
            .modifier(MuseumDockShell())
        }
    }

    private func card(_ price: MuseumPrice, stars: Int, wanted: Int) -> some View {
        let hall = state.halls
        let sites = MuseumParams.standard.sitesPerHall
        return VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.Takeover.openTitle(hall))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(
                    stars >= wanted
                        ? Words.Takeover.openReady(stars: wanted, hall: hall)
                        : Words.Takeover.hallHint(stars: wanted, hall: hall)
                )
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .accessibilityIdentifier("museum-open-note")
                Text(Words.Takeover.openInside(sites: sites, tickets: price.tickets))
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            starsRow(stars, wanted: wanted)
            MuseumGoalRow(
                figure: Words.Takeover.openTicketsNow(state.tickets, price.tickets),
                spoken: Words.Takeover.openTicketsSpoken(state.tickets, price.tickets),
                now: state.tickets, need: price.tickets, id: "museum-open-tickets"
            ) { MuseumTicketIcon(size: Theme.Part.hallIcon) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 「現在 3 星，要 4 星」。到了前面打勾。
    private func starsRow(_ stars: Int, wanted: Int) -> some View {
        HStack(alignment: .center, spacing: Gap.group) {
            Image(systemName: stars >= wanted ? "checkmark.circle.fill" : "star.fill")
                .resizable()
                .scaledToFit()
                .frame(width: Theme.Part.hallIcon, height: Theme.Part.hallIcon)
                .foregroundStyle(stars >= wanted ? Theme.income : Theme.accent)
                .accessibilityHidden(true)
            Text(Words.Takeover.openStarsNow(stars, wanted))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Words.Takeover.openStars)，\(Words.Takeover.openStarsNow(stars, wanted))")
        .accessibilityIdentifier("museum-open-stars")
    }

    /// 按鈕上寫現在卡在哪：星等不夠、門票還差幾張，都夠了寫開館要幾張。
    private func openButton(_ price: MuseumPrice, stars: Int, wanted: Int) -> some View {
        let short = max(0, price.tickets - state.tickets)
        let title: String
        if stars < wanted {
            title = Words.Takeover.openNeedsStars(wanted)
        } else if short > 0 {
            title = Words.Takeover.ticketsShort(short)
        } else {
            title = Words.Takeover.openButton(price.tickets)
        }
        return Button(action: onOpen) {
            MuseumMainLabel(title: title)
        }
        .buttonStyle(.press)
        .disabled(!MuseumRules.canOpenHall(state))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityIdentifier("museum-open")
    }
}

/// 一條進度：圖示、現在有多少、要多少。
private struct MuseumGoalRow<Icon: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    /// 「1,300 / 1,000」
    let figure: String
    /// 讀螢幕念的整句。
    let spoken: String
    let now: Int
    let need: Int
    let id: String
    @ViewBuilder let icon: Icon

    private var part: CGFloat { need > 0 ? min(1, CGFloat(now) / CGFloat(need)) : 1 }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Gap.tight) {
                    HStack(spacing: Gap.item) {
                        icon
                        figureText
                    }
                    bar
                }
            } else {
                HStack(spacing: Gap.group) {
                    icon
                    bar
                    figureText
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
    }

    private var figureText: some View {
        Text(figure)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .fixedSize()
    }

    private var bar: some View {
        Capsule()
            .fill(Theme.disabled)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(now >= need ? Theme.income : Theme.accent)
                        .frame(width: geo.size.width * part)
                }
            }
            .frame(height: Theme.Part.hallBar)
    }
}
