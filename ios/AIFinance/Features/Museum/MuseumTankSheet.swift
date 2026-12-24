import FinanceCore
import SwiftUI

/// 缸內：人氣怎麼來的、設成招牌、搬家、收魚、放魚、變大、造景。
struct MuseumTankSheet: View {
    let state: MuseumState
    let site: Int
    /// 遇到過的記帳小魚（MuseumFish.littleID）。
    let met: Set<String>
    let actions: MuseumTankActions

    @State private var showsOthers = false
    @State private var showsLittle = false
    @State private var showsDecor = false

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
                        decorations(tank)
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

    /// 已經最大的缸沒有東西可以整理，整區不出現。
    @ViewBuilder
    private func care(_ tank: MuseumTank) -> some View {
        if let price = MuseumRules.upgradePrice(at: site, state: state) {
            VStack(alignment: .leading, spacing: Gap.item) {
                MuseumSectionTitle(Words.MuseumHall.care)
                MuseumUpgradeRow(
                    tank: tank, price: price, plan: MuseumRules.payment(price.materials, of: tank.kind, from: state),
                    tickets: state.tickets, onUpgrade: actions.upgrade
                )
                .padding(.horizontal, Gap.cardPad)
                .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
            }
        }
    }

    // MARK: 造景

    /// 放好的在前面，接著是可以放的。
    private func decorations(_ tank: MuseumTank) -> some View {
        let shelf = MuseumDecorShelf(tank: tank, state: state)
        let offers = showsDecor ? shelf.offers : Array(shelf.offers.prefix(MuseumDecorShelf.preview))
        let all = MuseumRules.decorRoom(tank)
        let used = MuseumRules.decorUsed(tank)
        return VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.item) {
                MuseumSplit {
                    MuseumSectionTitle(Words.MuseumHall.decor)
                } trailing: {
                    MuseumCells(used: used, all: all, id: "museum-decor-slots")
                }
                MuseumRows(items: shelf.placed + offers, id: \.id) { decor in
                    MuseumDecorRow(
                        decor: decor, isPlaced: shelf.placed.contains(decor),
                        stored: MuseumDecorShelf.stored(decor, in: state),
                        cost: MuseumRules.decorCost(decor.id, state) ?? 0, fits: used < all, tickets: state.tickets,
                        onAdd: { actions.addDecor(decor) }, onTake: { actions.takeDecor(decor) }
                    )
                }
            }
            if used >= all {
                Text(Words.MuseumHall.decorFull(canGrow: MuseumRules.upgradePrice(at: site, state: state) != nil))
                    .font(Typo.footnote.font)
                    .foregroundStyle(Theme.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Gap.tight)
            }
            if offers.count < shelf.offers.count {
                more(Words.MuseumHall.showDecor, id: "museum-decor-more") { showsDecor = true }
            }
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
    let addDecor: (Decor) -> Void
    let takeDecor: (Decor) -> Void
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

/// 這一缸的造景：放好的，和還可以放的。
struct MuseumDecorShelf {
    /// 還沒攤開時，可以放的先列幾個。
    static let preview = 3

    /// 沉船在前，其他照放的先後。
    let placed: [Decor]
    /// 沉船最前面（約會的人想看），再來是收著的，剩下照目錄的順序。
    let offers: [Decor]

    init(tank: MuseumTank, state: MuseumState) {
        let ids: [String] = (tank.hasShip ? [Decor.shipID] : []) + tank.decor
        func order(_ decor: Decor) -> Int {
            if decor.id == Decor.shipID { return 0 }
            return Self.stored(decor, in: state) > 0 ? 1 : 2
        }
        placed = ids.compactMap { Decor.named($0) }
        offers = Decor.all.filter { !ids.contains($0.id) }.enumerated().sorted { a, b in
            (order(a.element), a.offset) < (order(b.element), b.offset)
        }.map(\.element)
    }

    /// 收著幾個，放了不用門票。
    static func stored(_ decor: Decor, in state: MuseumState) -> Int {
        decor.id == Decor.shipID ? state.freeShips : (state.decorStock[decor.id] ?? 0)
    }
}
