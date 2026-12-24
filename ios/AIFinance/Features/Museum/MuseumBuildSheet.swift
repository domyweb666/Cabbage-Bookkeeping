import FinanceCore
import SwiftUI

/// 蓋缸：四種缸排成清單，寫隔壁會讓人氣加減多少、會用掉什麼、付不起時還差什麼。
struct MuseumBuildSheet: View {
    let state: MuseumState
    let site: Int
    let onBuild: (MuseumKind) -> Void
    let onClose: () -> Void

    var body: some View {
        if let price = MuseumRules.buildPrice(at: site, state: state) {
            VStack(spacing: 0) {
                MuseumSheetHead(
                    title: Words.MuseumHall.buildTitle, note: Words.MuseumHall.eachTank(price),
                    closeID: "museum-build-close", onClose: onClose
                )
                ScrollView { list(price) }
            }
        } else {
            Color.clear
        }
    }

    private func list(_ price: MuseumPrice) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            MuseumRows(items: MuseumKind.allCases, id: \.self) { kind in
                MuseumBuildRow(state: state, site: site, kind: kind, price: price) { onBuild(kind) }
            }
            Text(Words.MuseumHall.buildHint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.tight)
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
        .padding(.bottom, Theme.pageBottom)
    }
}

private struct MuseumBuildRow: View {
    let state: MuseumState
    let site: Int
    let kind: MuseumKind
    let price: MuseumPrice
    let onBuild: () -> Void

    private var plan: MuseumPayment { MuseumRules.payment(price.materials, of: kind, from: state) }

    private var lines: [String] {
        var lines = Words.MuseumHall.payment(plan, of: kind)
        let short = price.tickets - state.tickets
        if short > 0 { lines.append(Words.MuseumHall.ticketsShort(short)) }
        return lines
    }

    var body: some View {
        let canBuild = plan.short == 0 && state.tickets >= price.tickets
        let percent = MuseumIncome.neighborPercent(for: kind, at: site, state: state)
        MuseumItemRow(title: Words.Museum.tank(kind), lines: lines) {
            MuseumTankImage(kind, size: Theme.Part.hallTank)
                .clipShape(.rect(cornerRadius: Theme.Part.hallTankRadius))
        } badge: {
            if percent != 0 {
                MuseumTag(Words.MuseumHall.popularityChange(percent), percent < 0 ? .warn : .good)
            }
        } trailing: {
            Button(action: onBuild) {
                MuseumSoftLabel(title: canBuild ? Words.MuseumHall.build : Words.MuseumHall.notEnough)
            }
            .buttonStyle(.press)
            .disabled(!canBuild)
            .accessibilityLabel(Words.MuseumHall.spokenBuild(kind))
            .accessibilityValue(canBuild ? "" : Words.MuseumHall.notEnough)
            .accessibilityHint(lines.joined(separator: "，"))
            .accessibilityIdentifier("museum-build-\(kind.rawValue)")
        }
    }
}

// MARK: - 清單

/// 白卡片裡的一排排，中間細線。
struct MuseumRows<Item, ID: Hashable, Row: View>: View {
    private let items: [Item]
    private let id: KeyPath<Item, ID>
    private let row: (Item) -> Row

    init(items: [Item], id: KeyPath<Item, ID>, @ViewBuilder row: @escaping (Item) -> Row) {
        self.items = items
        self.id = id
        self.row = row
    }

    var body: some View {
        LazyVStack(spacing: 0) {
            ForEach(items, id: id) { item in
                VStack(spacing: 0) {
                    if item[keyPath: id] != items.first?[keyPath: id] { RowDivider() }
                    row(item)
                }
            }
        }
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}

/// 一列：左邊圖、中間名字和幾行小字、右邊按鈕。
struct MuseumItemRow<Picture: View, Badge: View, Trailing: View>: View {
    let title: String
    let lines: [String]
    @ViewBuilder let picture: Picture
    @ViewBuilder let badge: Badge
    @ViewBuilder let trailing: Trailing

    var body: some View {
        MuseumSplit {
            HStack(spacing: Gap.group) {
                picture.accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    MuseumFlow {
                        Text(title)
                            .font(Typo.headline.font)
                            .foregroundStyle(Theme.primaryText)
                        badge
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(Typo.footnote.font.monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .combine)
        } trailing: {
            trailing
        }
        .padding(.vertical, Gap.rowPadV)
    }
}
