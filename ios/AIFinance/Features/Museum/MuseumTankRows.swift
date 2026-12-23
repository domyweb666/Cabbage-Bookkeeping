import FinanceCore
import SwiftUI

// 缸內視窗裡的每一塊：人氣卡、幾格、一條魚、變大、沉船。

struct MuseumSectionTitle: View {
    let title: String

    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .padding(.horizontal, Gap.tight)
            .accessibilityAddTraits(.isHeader)
    }
}

/// 人氣多少、怎麼來的，下面設成招牌和搬家。
struct MuseumScoreCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let score: MuseumScore
    let isStar: Bool
    let canBeStar: Bool
    let onStar: () -> Void
    let onMove: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            figure
            MuseumFlow {
                MuseumTag(Words.MuseumHall.fishBase(score.base), .plain)
                ForEach(Array(score.reasons.enumerated()), id: \.offset) { _, reason in
                    MuseumTag(Words.MuseumHall.reason(reason), reason == .same ? .warn : .good)
                }
            }
            buttons.padding(.top, Gap.tight)
        }
        .card()
    }

    private var figure: some View {
        VStack(alignment: .leading, spacing: Gap.tight) {
            MuseumSplit {
                Text(Words.MuseumHall.popularity)
            } trailing: {
                Text(Words.MuseumHall.sells(score.popularity)).monospacedDigit()
            }
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            AmountText(
                text: "\(score.popularity)", value: score.popularity, font: Typo.largeTitle.font
            )
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            Words.MuseumHall.spokenPopularity(score.popularity) + "，" + Words.MuseumHall.sells(score.popularity)
        )
        .accessibilityIdentifier("museum-popularity")
    }

    @ViewBuilder private var buttons: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: Gap.item) { both }
        } else {
            HStack(spacing: Gap.group) { both }
        }
    }

    @ViewBuilder private var both: some View {
        Button(action: onStar) {
            MuseumSoftLabel(
                title: isStar ? Words.MuseumHall.isStar : Words.MuseumHall.setStar, symbol: "star.fill", fills: true
            )
        }
        .buttonStyle(.press)
        .disabled(isStar || !canBeStar)
        .accessibilityIdentifier("museum-set-star")
        Button(action: onMove) {
            MuseumSoftLabel(title: Words.MuseumHall.move, symbol: "arrow.left.arrow.right", fills: true)
        }
        .buttonStyle(.press)
        .accessibilityIdentifier("museum-move")
    }
}

/// 「▬▬▬▭ 3 / 4 格」
struct MuseumCells: View {
    let used: Int
    let all: Int

    var body: some View {
        HStack(spacing: Gap.tight) {
            ForEach(0..<all, id: \.self) { index in
                Capsule()
                    .fill(index < used ? Theme.accent : Theme.disabled)
                    .frame(width: Theme.Part.hallCellWidth, height: Theme.Part.hallCellHeight)
            }
            Text(Words.MuseumHall.slots(used, all))
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.secondaryText)
                .lineLimit(1)
                .fixedSize()
                .padding(.leading, Gap.tight)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumHall.spokenSlots(used, all))
        .accessibilityIdentifier("museum-slots")
    }
}

/// 清單左邊的魚。
struct MuseumFishPicture: View {
    let id: String
    var size: CGFloat = Theme.Part.hallFish

    var body: some View {
        MuseumFishImage(id, size: size)
            .clipShape(.rect(cornerRadius: Theme.badgeRadius))
    }
}

/// 缸裡的一條魚。
struct MuseumInsideRow: View {
    let id: String
    let index: Int
    let onTake: () -> Void

    /// 不認得的魚（比這一版新的存檔）不寫人氣。
    private var lines: [String] {
        guard let fish = MuseumFish.named(id) else { return [] }
        return [Words.MuseumHall.spokenPopularity(MuseumParams.standard.popularity(of: fish.size))]
    }

    var body: some View {
        MuseumItemRow(title: Words.Museum.fish(id), lines: lines) {
            MuseumFishPicture(id: id)
        } badge: {
            EmptyView()
        } trailing: {
            Button(action: onTake) { MuseumSoftLabel(title: Words.MuseumHall.take) }
                .buttonStyle(.press)
                .accessibilityLabel(Words.MuseumHall.spokenTake(Words.Museum.fish(id)))
                .accessibilityIdentifier("museum-take-\(index)")
        }
    }
}

/// 可以放進來的一種魚：收起來的直接放，沒有就用門票買。
struct MuseumShelfRow: View {
    let fish: MuseumFish
    let kind: MuseumKind
    /// 收起來的有幾條。
    let owned: Int
    let room: Int
    let tickets: Int
    let onAdd: () -> Void

    private var cost: Int { MuseumParams.standard.tickets(for: fish.size) }
    private var name: String { Words.Museum.fish(fish.id) }
    private var fits: Bool { room >= fish.size.slots }

    private var lines: [String] {
        var lines = [
            Words.MuseumHall.fishLine(
                owned: owned, slots: fish.size.slots, popularity: MuseumParams.standard.popularity(of: fish.size)
            ),
        ]
        if let home = fish.home, home != kind { lines.append(Words.MuseumHall.likes(home)) }
        if !fits { lines.append(Words.MuseumHall.slotsShort(fish.size.slots - room)) }
        if fits, owned == 0, tickets < cost { lines.append(Words.MuseumHall.ticketsShort(cost - tickets)) }
        return lines
    }

    var body: some View {
        MuseumItemRow(title: name, lines: lines) {
            MuseumFishPicture(id: fish.id)
        } badge: {
            EmptyView()
        } trailing: {
            if fits {
                button
            } else {
                Text(Words.MuseumHall.noRoom)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize()
            }
        }
    }

    private var button: some View {
        Button(action: onAdd) {
            MuseumSoftLabel(
                title: owned > 0 ? Words.MuseumHall.putIn : Money.grouped(cost), isPrice: owned == 0
            )
        }
        .buttonStyle(.press)
        .disabled(owned == 0 && tickets < cost)
        .accessibilityLabel(
            owned > 0 ? Words.MuseumHall.spokenPutIn(name) : Words.MuseumHall.spokenBuy(name, cost)
        )
        .accessibilityIdentifier("museum-fish-\(fish.id)")
    }
}

/// 變大。材料、門票哪個不夠就寫哪個，兩個都不夠兩行都寫。
struct MuseumUpgradeRow: View {
    let tank: MuseumTank
    let price: MuseumPrice
    let plan: MuseumPayment
    let tickets: Int
    let onUpgrade: () -> Void

    private var title: String {
        Words.MuseumHall.grow(MuseumParams.standard.capacity[tank.level + 1])
    }

    private var lines: [String] {
        var lines = Words.MuseumHall.payment(plan, of: tank.kind)
        if tickets < price.tickets { lines.append(Words.MuseumHall.ticketsShort(price.tickets - tickets)) }
        return lines
    }

    var body: some View {
        MuseumItemRow(title: title, lines: lines) {
            MuseumTankImage(tank.kind, size: Theme.Part.hallTank)
                .clipShape(.rect(cornerRadius: Theme.Part.hallTankRadius))
        } badge: {
            EmptyView()
        } trailing: {
            Button(action: onUpgrade) {
                MuseumSoftLabel(title: Money.grouped(price.tickets), isPrice: true)
            }
            .buttonStyle(.press)
            .disabled(plan.short > 0 || tickets < price.tickets)
            .accessibilityLabel(Words.MuseumHall.spokenBuy(title, price.tickets))
            .accessibilityIdentifier("museum-upgrade")
        }
    }
}

/// 沉船，一缸一艘。
struct MuseumShipRow: View {
    /// 沉船在造景目錄（Decor.id）的代號。
    private static let shipID = "G07"

    let hasShip: Bool
    let cost: Int
    let tickets: Int
    let onShip: () -> Void

    private var lines: [String] {
        var lines = [Words.MuseumHall.shipNote]
        guard !hasShip else { return lines }
        if cost == 0 { lines.append(Words.MuseumHall.shipFree) }
        if tickets < cost { lines.append(Words.MuseumHall.ticketsShort(cost - tickets)) }
        return lines
    }

    var body: some View {
        MuseumItemRow(title: Words.MuseumHall.ship, lines: lines) {
            MuseumDecorImage(Self.shipID, size: Theme.Part.hallTank)
                .clipShape(.rect(cornerRadius: Theme.Part.hallTankRadius))
        } badge: {
            EmptyView()
        } trailing: {
            if hasShip {
                Text(Words.MuseumHall.shipDone)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize()
                    .accessibilityIdentifier("museum-ship-done")
            } else {
                button
            }
        }
    }

    private var button: some View {
        Button(action: onShip) {
            MuseumSoftLabel(
                title: cost == 0 ? Words.MuseumHall.putIn : Money.grouped(cost), isPrice: cost > 0
            )
        }
        .buttonStyle(.press)
        .disabled(tickets < cost)
        .accessibilityLabel(
            cost == 0 ? Words.MuseumHall.spokenPutIn(Words.MuseumHall.ship)
                : Words.MuseumHall.spokenBuy(Words.MuseumHall.ship, cost)
        )
        .accessibilityIdentifier("museum-ship")
    }
}
