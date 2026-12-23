import FinanceCore
import SwiftUI

/// 缸內：人氣怎麼來的、設成招牌、搬家、收魚、放魚、變大、放沉船。
struct MuseumTankSheet: View {
    let state: MuseumState
    let site: Int
    /// 遇到過的記帳小魚（MuseumFish.littleID）。
    let met: Set<String>
    let actions: MuseumTankActions

    @State private var showsOthers = false
    @State private var showsLittle = false

    var body: some View {
        if let tank = state.tank(at: site), let score = MuseumIncome.score(at: site, state: state) {
            VStack(spacing: 0) {
                MuseumSheetHead(
                    title: Words.Museum.tank(tank.kind), closeID: "museum-tank-close", onClose: actions.close
                )
                ScrollView {
                    VStack(alignment: .leading, spacing: Gap.section) {
                        MuseumScoreCard(
                            score: score, isStar: state.star == site, canBeStar: !tank.fish.isEmpty,
                            onStar: actions.star, onMove: actions.move
                        )
                        inside(tank)
                        shelves(tank)
                        care(tank)
                    }
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.top, Gap.item)
                    .padding(.bottom, Theme.pageBottom)
                }
            }
        } else {
            Color.clear
        }
    }

    // MARK: 缸裡的魚

    private func inside(_ tank: MuseumTank) -> some View {
        let all = MuseumParams.standard.capacity[tank.level]
        let used = all - MuseumRules.room(in: tank)
        return VStack(alignment: .leading, spacing: Gap.item) {
            MuseumSplit {
                MuseumSectionTitle(Words.MuseumHall.fishInside)
            } trailing: {
                MuseumCells(used: used, all: all)
            }
            if tank.fish.isEmpty {
                Text(Words.MuseumHall.noFish)
                    .font(Typo.subheadline.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                MuseumRows(items: Array(tank.fish.indices), id: \.self) { index in
                    MuseumInsideRow(id: tank.fish[index], index: index) { actions.take(index) }
                }
            }
        }
    }

    // MARK: 可以放的魚

    private func shelves(_ tank: MuseumTank) -> some View {
        let shelf = MuseumShelf(tank: tank, state: state, met: met)
        return VStack(alignment: .leading, spacing: Gap.group) {
            shelfList(Words.MuseumHall.likesHere, shelf.here, tank: tank)
            if !shelf.others.isEmpty {
                if showsOthers || shelf.ownsOther {
                    shelfList(Words.MuseumHall.otherFish, shelf.others, tank: tank)
                } else {
                    more(Words.MuseumHall.showOthers, id: "museum-more-fish") { showsOthers = true }
                }
            }
            if !shelf.little.isEmpty {
                if showsLittle || shelf.ownsLittle {
                    shelfList(Words.MuseumHall.littleFish, shelf.little, tank: tank)
                } else {
                    more(Words.MuseumHall.showLittle, id: "museum-more-little") { showsLittle = true }
                }
            }
        }
    }

    private func shelfList(_ title: String, _ fish: [MuseumFish], tank: MuseumTank) -> some View {
        let room = MuseumRules.room(in: tank)
        return VStack(alignment: .leading, spacing: Gap.item) {
            MuseumSectionTitle(title)
            MuseumRows(items: fish, id: \.id) { each in
                MuseumShelfRow(
                    fish: each, kind: tank.kind, owned: state.store.filter { $0 == each.id }.count, room: room,
                    tickets: state.tickets
                ) { actions.add(each) }
            }
        }
    }

    private func more(_ title: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { MuseumSoftLabel(title: title) }
            .buttonStyle(.press)
            .accessibilityIdentifier(id)
    }

    // MARK: 整理這一缸

    private func care(_ tank: MuseumTank) -> some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            MuseumSectionTitle(Words.MuseumHall.care)
            VStack(spacing: 0) {
                if let price = MuseumRules.upgradePrice(at: site, state: state) {
                    MuseumUpgradeRow(
                        tank: tank, price: price, plan: MuseumRules.payment(price.materials, of: tank.kind, from: state),
                        tickets: state.tickets, onUpgrade: actions.upgrade
                    )
                    RowDivider()
                }
                MuseumShipRow(
                    hasShip: tank.hasShip, cost: MuseumRules.shipCost(state), tickets: state.tickets,
                    onShip: actions.ship
                )
            }
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
        }
    }
}

/// 缸內每一顆按鈕要做的事，都由 MuseumView 做。
struct MuseumTankActions {
    let close: () -> Void
    let star: () -> Void
    let move: () -> Void
    /// 收起缸裡的第幾條。
    let take: (Int) -> Void
    let add: (MuseumFish) -> Void
    let upgrade: () -> Void
    let ship: () -> Void
}

/// 可以放進這一缸的魚，分成三堆。收起來的排前面，再來小的先。
struct MuseumShelf {
    /// 喜歡這種缸的。
    let here: [MuseumFish]
    let others: [MuseumFish]
    /// 遇到過的記帳小魚。
    let little: [MuseumFish]
    /// 其他的魚、記帳小魚裡有沒有收起來的，有就直接攤開。
    let ownsOther: Bool
    let ownsLittle: Bool

    init(tank: MuseumTank, state: MuseumState, met: Set<String>) {
        let store = Set(state.store)
        func shown(_ fish: MuseumFish) -> Bool {
            store.contains(fish.id) || MuseumRules.isOnSale(fish, state: state, met: met)
        }
        func sorted(_ list: [MuseumFish]) -> [MuseumFish] {
            list.enumerated().sorted { a, b in
                Self.order(a.element, a.offset, store, tank.kind) < Self.order(b.element, b.offset, store, tank.kind)
            }.map(\.element)
        }
        let big = sorted(MuseumFish.all.filter(shown))
        here = big.filter { $0.home == tank.kind }
        others = big.filter { $0.home != tank.kind }
        little = sorted(MuseumFish.little.filter(shown))
        ownsOther = others.contains { store.contains($0.id) }
        ownsLittle = little.contains { store.contains($0.id) }
    }

    private static func order(
        _ fish: MuseumFish, _ index: Int, _ store: Set<String>, _ kind: MuseumKind
    ) -> (Int, Int, Int, Int) {
        (store.contains(fish.id) ? 0 : 1, fish.size.rawValue, fish.home == kind ? 0 : 1, index)
    }
}
