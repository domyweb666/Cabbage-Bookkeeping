import FinanceCore
import SwiftUI

/// 選到還沒開的館：下面那張卡寫還差多少、怎麼拿，夠了就在這裡開。
struct MuseumOpenCard: View {
    let state: MuseumState
    let onOpen: () -> Void

    var body: some View {
        if let price = MuseumRules.nextHallPrice(state) {
            // 字大到放不下時上面用捲的，按鈕固定在下面，一定看得到。
            ViewThatFits(in: .vertical) {
                VStack(spacing: Gap.group) {
                    card(price)
                    openButton
                }
                VStack(spacing: Gap.group) {
                    ScrollView { card(price) }
                    openButton
                }
            }
            .padding(Gap.cardPad)
            .modifier(MuseumDockShell())
        }
    }

    private func card(_ price: MuseumPrice) -> some View {
        let canOpen = MuseumRules.canOpenHall(state)
        let hall = state.halls
        let materialsShort = max(0, price.materials - state.materials)
        let ticketsShort = max(0, price.tickets - state.tickets)
        return VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(canOpen ? Words.MuseumHall.canOpen(hall) : Words.MuseumHall.building(hall))
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(Words.MuseumHall.openNote)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: Gap.tight) {
                MuseumGoalRow(
                    name: Words.MuseumHall.materials, now: state.materials, need: price.materials,
                    id: "museum-open-materials"
                ) { MuseumMaterialIcon(nil, size: Theme.Part.hallIcon) }
                note(materialsShort > 0 ? Words.MuseumNeeds.anyShort(materialsShort) : Words.MuseumNeeds.materialsEnough)
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                MuseumGoalRow(
                    name: Words.MuseumHall.ticket, now: state.tickets, need: price.tickets, id: "museum-open-tickets"
                ) { MuseumTicketIcon(size: Theme.Part.hallIcon) }
                note(ticketsShort > 0 ? Words.MuseumNeeds.ticketsShort(ticketsShort) : Words.MuseumNeeds.ticketsEnough)
            }
            // 哪一種材料都收，按之前先看得到會扣哪幾種。
            if canOpen {
                MuseumPayLine(
                    plan: MuseumRules.payment(price.materials, of: nil, from: state), tickets: price.tickets
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var openButton: some View {
        Button(action: onOpen) {
            MuseumMainLabel(title: Words.MuseumHall.open(state.halls))
        }
        .buttonStyle(.press)
        .disabled(!MuseumRules.canOpenHall(state))
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityIdentifier("museum-open")
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 一條進度：圖示、現在有多少、要多少。
private struct MuseumGoalRow<Icon: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let name: String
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
                        figure
                    }
                    bar
                }
            } else {
                HStack(spacing: Gap.group) {
                    icon
                    bar
                    figure
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.spokenProgress(name, now, need))
        .accessibilityIdentifier(id)
    }

    private var figure: some View {
        Text(Words.MuseumHall.progress(now, need))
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
