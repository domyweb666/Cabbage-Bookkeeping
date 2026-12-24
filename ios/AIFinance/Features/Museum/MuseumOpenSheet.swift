import FinanceCore
import SwiftUI

/// 選到還沒開的館：下面那張卡寫還差多少，夠了就在這裡開。
struct MuseumOpenCard: View {
    let state: MuseumState
    let onOpen: () -> Void

    var body: some View {
        if let price = MuseumRules.nextHallPrice(state) {
            card(price)
        }
    }

    private func card(_ price: MuseumPrice) -> some View {
        let canOpen = MuseumRules.canOpenHall(state)
        let hall = state.halls
        let lacking = Words.MuseumHall.lacking(
            materials: price.materials - state.materials, tickets: price.tickets - state.tickets
        )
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
            MuseumGoalRow(
                name: Words.MuseumHall.materials, now: state.materials, need: price.materials, id: "museum-open-materials"
            ) { MuseumMaterialIcon(nil, size: Theme.Part.hallIcon) }
            MuseumGoalRow(
                name: Words.MuseumHall.ticket, now: state.tickets, need: price.tickets, id: "museum-open-tickets"
            ) { MuseumTicketIcon(size: Theme.Part.hallIcon) }
            Button(action: onOpen) {
                MuseumMainLabel(title: canOpen ? Words.MuseumHall.open(hall) : lacking ?? Words.MuseumHall.notEnough)
            }
            .buttonStyle(.press)
            .disabled(!canOpen)
            .accessibilityIdentifier("museum-open")
        }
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
