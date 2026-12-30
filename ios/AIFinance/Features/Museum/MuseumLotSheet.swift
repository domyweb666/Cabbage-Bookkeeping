import FinanceCore
import SwiftUI

// 空地：一間館一塊，蓋紀念品店、小吃部、休息區其中一樣。這個檔是按了空地開的視窗。
// 還不能蓋寫一句；能蓋沒蓋是三選一（MuseumLotChoices）；蓋好了是店或休息區的那幾張卡（MuseumLotBuilt）。
// 規則在 FinanceCore 的 MuseumLots，這裡只畫。字在 Words.Lots。

extension Theme.Part {
    /// 設施視窗裡空地那一列左邊的小圖。
    static let lotIconSmall: CGFloat = 40
    /// 空地小圖裡的符號佔多大。
    static let lotIconShare: CGFloat = 0.42
}

/// 開哪一館的空地視窗。視窗跟著這個走（sheet(item:)），不會開到上一次那一館。
struct MuseumLotPick: Identifiable, Equatable {
    let hall: Int
    var id: Int { hall }
}

/// 空地視窗按下去要做的事。動作在 MuseumView+Lots.swift。
struct MuseumLotActions {
    let build: (MuseumLotKind) -> Void
    let upgrade: () -> Void
    /// 補幾份。
    let restock: (Int) -> Void
    let change: (MuseumLotKind) -> Void
    let close: () -> Void
}

/// 畫面要寫的幾個數字，從規則換算過來。
enum MuseumLotFacts {
    private static let params = MuseumParams.standard

    /// 這一種在這一級做什麼，一到兩行。
    static func lines(_ kind: MuseumLotKind, level: Int) -> [String] {
        guard let goods = kind.goods else {
            return [Words.Lots.lounge(boost: params.loungeBoost(level: level), own: params.loungeOwn(level: level))]
        }
        let days = max(1, params.shopDays(of: kind, level: level))
        return [
            Words.Lots.sells(params.shopPercent(of: kind, level: level)),
            Words.Lots.goods(goods, days: days, room: params.shopRoom(of: kind, level: level) / days),
        ]
    }

    /// 升到這一級換到什麼：紀念品店賣更多，小吃部一份貨開更久，休息區讓別人多賣更多。
    static func upgradeEffect(_ kind: MuseumLotKind, level: Int) -> String {
        switch kind {
        case .gift:
            return Words.Lots.sells(params.shopPercent(of: kind, level: level))
        case .snack:
            return Words.Lots.lasts(.food, days: params.shopDays(of: kind, level: level))
        case .lounge:
            return Words.Lots.lounge(boost: params.loungeBoost(level: level), own: params.loungeOwn(level: level))
        }
    }

    /// 店裡的貨算成幾份。不滿一份的算一份。
    static func items(_ lot: MuseumLot) -> Int {
        let days = max(1, params.shopDays(of: lot.kind, level: lot.level))
        return (lot.stock + days - 1) / days
    }

    /// 這間店最多放幾份。
    static func room(_ lot: MuseumLot) -> Int {
        params.shopRoom(of: lot.kind, level: lot.level) / max(1, params.shopDays(of: lot.kind, level: lot.level))
    }

    /// 照今天的客人，這一種、這一級一天大約多賣幾張。
    static func guess(_ kind: MuseumLotKind, level: Int, state: MuseumState, guest: MuseumGuest) -> Int {
        let sold = MuseumIncome.takings(state, guest: guest).total
        return MuseumIncome.lotSale(of: kind, level: level, tickets: sold, state: state)
    }

    static func guessLine(_ kind: MuseumLotKind, level: Int, state: MuseumState, guest: MuseumGuest) -> String? {
        let tickets = guess(kind, level: level, state: state, guest: guest)
        guard tickets > 0 else { return nil }
        return kind.isShop ? Words.Lots.shopGuess(tickets) : Words.Lots.loungeGuess(tickets)
    }
}

/// 空地的小圖：三種各一個符號，還沒蓋是加號。
struct MuseumLotIcon: View {
    let kind: MuseumLotKind?
    var size: CGFloat = Theme.Part.hallTank

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * Theme.Part.lotIconShare, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.Part.hallTankRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    private var symbol: String {
        switch kind {
        case .gift?: "gift.fill"
        case .snack?: "cup.and.saucer.fill"
        case .lounge?: "sofa.fill"
        case nil: "plus"
        }
    }
}

// MARK: - 視窗

/// 按空地開的視窗。said 是剛做完那一句：館上面那一句被視窗蓋住，所以這裡自己再寫一次。
struct MuseumLotSheet: View {
    let state: MuseumState
    let hall: Int
    let guest: MuseumGuest
    /// 今天記過了（或按過「今天沒花錢」），館有開。
    let hasRecorded: Bool
    let said: String?
    let actions: MuseumLotActions

    var body: some View {
        VStack(spacing: 0) {
            if let lot = state.lot(at: hall) {
                MuseumSheetHead(
                    title: Words.Lots.name(lot.kind), note: Words.Lots.title(hall), closeID: "museum-lot-close",
                    onClose: actions.close
                )
                ScrollView {
                    MuseumLotBuilt(
                        state: state, hall: hall, lot: lot, guest: guest, hasRecorded: hasRecorded, actions: actions
                    )
                    .padding(.horizontal, Gap.screenMargin)
                    .padding(.top, Gap.item)
                    .padding(.bottom, Gap.section)
                }
                .scrollBounceBehavior(.basedOnSize)
            } else if MuseumRules.lotsAreOpen(state), let price = MuseumRules.lotBuildPrice(at: hall, state: state) {
                MuseumLotChoices(
                    state: state, hall: hall, guest: guest, price: price, onBuild: actions.build,
                    onClose: actions.close
                )
            } else {
                MuseumSheetHead(title: Words.Lots.title(hall), closeID: "museum-lot-close", onClose: actions.close)
                locked
                Spacer(minLength: 0)
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
    }

    private var locked: some View {
        Text(Words.Lots.locked(need: MuseumParams.standard.costFromTanks, have: state.tankCount))
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .padding(.horizontal, Gap.screenMargin)
            .padding(.top, Gap.item)
            .accessibilityIdentifier("museum-lot-locked")
    }

    @ViewBuilder private var saidView: some View {
        if let said {
            Text(said)
                .font(Typo.subheadline.font.monospacedDigit())
                .foregroundStyle(Theme.background)
                .multilineTextAlignment(.center)
                .padding(.horizontal, Gap.cardPad)
                .padding(.vertical, Gap.item)
                .background(Theme.primaryText, in: .rect(cornerRadius: Theme.keyRadius, style: .continuous))
                .padding(.horizontal, Gap.screenMargin)
                .padding(.bottom, Gap.group)
                .allowsHitTesting(false)
                .transition(.opacity)
                .accessibilityIdentifier("museum-lot-note")
        }
    }
}

// MARK: - 三選一

/// 能蓋還沒蓋：三種一種一張卡，先選一種，下面一顆金黃的蓋。不幫玩家選，一打開三張都沒選。
private struct MuseumLotChoices: View {
    let state: MuseumState
    let hall: Int
    let guest: MuseumGuest
    let price: MuseumPrice
    let onBuild: (MuseumLotKind) -> Void
    let onClose: () -> Void

    @State private var picked: MuseumLotKind?

    var body: some View {
        // 只認手上的門票，等著收的要先收。
        let shortTickets = max(0, price.tickets - state.tickets)
        let shortMaterials = MuseumRules.payment(price.materials, of: nil, from: state).short
        let canBuild = MuseumRules.canBuildLot(at: hall, state: state)
        VStack(spacing: 0) {
            MuseumSheetHead(
                title: Words.Lots.title(hall), note: Words.Lots.chooseNote(price), closeID: "museum-lot-close",
                onClose: onClose
            )
            ScrollView { list }
                .scrollBounceBehavior(.basedOnSize)
            MuseumSheetFoot(
                note: shortTickets > 0 && state.due > 0 ? Words.Takeover.collectFirst(state.due) : nil,
                title: footTitle(canBuild: canBuild, materials: shortMaterials, tickets: shortTickets),
                id: "museum-lot-go"
            ) {
                if let picked { onBuild(picked) }
            }
            .disabled(picked == nil || !canBuild)
        }
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            ForEach(MuseumLotKind.allCases, id: \.self) { kind in
                MuseumLotChoiceRow(kind: kind, lines: lines(kind), isPicked: kind == picked) { pick(kind) }
            }
            Text(Words.Lots.chooseHint)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Gap.tight)
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
        .padding(.bottom, Gap.section)
    }

    /// 這一種做什麼，再加一句照今天的客人大約多賣幾張。
    private func lines(_ kind: MuseumLotKind) -> [String] {
        var lines = MuseumLotFacts.lines(kind, level: 1)
        if let guess = MuseumLotFacts.guessLine(kind, level: 1, state: state, guest: guest) { lines.append(guess) }
        return lines
    }

    private func footTitle(canBuild: Bool, materials: Int, tickets: Int) -> String {
        if !canBuild, materials > 0 || tickets > 0 { return Words.Costs.short(materials: materials, tickets: tickets) }
        guard let picked else { return Words.Lots.pickFirst }
        return Words.Lots.build(picked)
    }

    private func pick(_ kind: MuseumLotKind) {
        guard kind != picked else { return }
        Haptics.selected()
        picked = kind
    }
}

/// 一種可以蓋的：小圖、名字、一個小標、兩三行它做什麼。
private struct MuseumLotChoiceRow: View {
    let kind: MuseumLotKind
    let lines: [String]
    let isPicked: Bool
    let onPick: () -> Void

    var body: some View {
        Button(action: onPick) {
            MuseumItemRow(title: Words.Lots.name(kind), lines: lines) {
                MuseumLotIcon(kind: kind)
            } badge: {
                MuseumTag(Words.Lots.mark(kind), .plain)
            } trailing: {
                MuseumPickMark(isOn: isPicked)
            }
            .multilineTextAlignment(.leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Lots.pickSpoken(kind, lines: lines))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
        .accessibilityIdentifier("museum-lot-pick-\(kind.rawValue)")
        .modifier(MuseumPickCard(isPicked: isPicked))
    }
}

// MARK: - 蓋好了

/// 蓋好的店或休息區：現在怎麼樣、貨和補貨（店才有）、升級、改蓋。這一頁沒有金黃的按鈕，都是淡底的。
private struct MuseumLotBuilt: View {
    let state: MuseumState
    let hall: Int
    let lot: MuseumLot
    let guest: MuseumGuest
    let hasRecorded: Bool
    let actions: MuseumLotActions

    /// 按了「改成〇〇」，等確認的那一種。
    @State private var pending: MuseumLotKind?

    var body: some View {
        VStack(spacing: Gap.section) {
            statusCard
            if let goods = lot.kind.goods { stockCard(goods) }
            upgradeCard
            changeCard
        }
        .alert(
            pending.map { Words.Lots.changeAsk($0) } ?? "",
            isPresented: Binding(get: { pending != nil }, set: { isOn in if !isOn { pending = nil } }),
            presenting: pending
        ) { kind in
            Button(Words.Lots.changeGo) { actions.change(kind) }
            Button(Words.cancel, role: .cancel) {}
        } message: { kind in
            Text(changeBody(kind))
        }
    }

    // MARK: 現在怎麼樣

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            MuseumFlow {
                MuseumTag(Words.Costs.level(lot.level), .plain)
                    .accessibilityIdentifier("museum-lot-level")
                if lot.kind.isShop {
                    MuseumTag(lot.stock > 0 ? Words.Lots.hasStock : Words.Lots.noStock, lot.stock > 0 ? .good : .warn)
                        .accessibilityIdentifier("museum-lot-open")
                }
            }
            if lot.kind.isShop {
                lotLine(openLine)
                lotLine(Words.Lots.sells(MuseumParams.standard.shopPercent(of: lot.kind, level: lot.level)))
            } else {
                lotLine(
                    Words.Lots.loungeNow(
                        boost: MuseumParams.standard.loungeBoost(level: lot.level),
                        own: MuseumParams.standard.loungeOwn(level: lot.level)
                    )
                )
                .accessibilityIdentifier("museum-lot-now")
            }
            if let guess = MuseumLotFacts.guessLine(lot.kind, level: lot.level, state: state, guest: guest) {
                lotNote(guess)
            }
            if lot.kind == .lounge, !state.lots.contains(where: { $0?.kind.isShop == true }) {
                lotNote(Words.Lots.loungeAlone)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var openLine: String {
        guard lot.stock > 0 else { return buyerRestocks ? Words.Staff.buyerWillLine : Words.Lots.closedNoStock }
        return hasRecorded ? Words.Lots.openToday : Words.Lots.openWhenRecorded
    }

    /// 這間店沒貨，但採購員開館那天會先補一份。
    private var buyerRestocks: Bool {
        let plan = MuseumRules.buyerPlan(state)
        return plan.indices.contains(hall) && plan[hall] > 0
    }

    // MARK: 貨

    private func stockCard(_ goods: MuseumKind) -> some View {
        let room = MuseumLotFacts.room(lot)
        let able = MuseumRules.restockable(at: hall, state: state)
        let space = MuseumRules.restockRoom(at: hall, state: state)
        let each = MuseumIncome.ticketsPerItem(at: hall, state: state, guest: guest)
        return VStack(alignment: .leading, spacing: Gap.item) {
            lotTitle(Words.Lots.stockTitle)
            lotLine(Words.Lots.stock(items: MuseumLotFacts.items(lot), room: room, days: lot.stock))
                .accessibilityIdentifier("museum-lot-stock")
            if each > 0 {
                lotLine(Words.Lots.perItem(goods, tickets: each))
                    .accessibilityIdentifier("museum-lot-per-item")
            }
            if space == 0 {
                lotNote(Words.Lots.full(room))
                    .accessibilityIdentifier("museum-lot-full")
            } else if able == 0 {
                lotNote(Words.Lots.noGoods(goods))
                    .accessibilityIdentifier("museum-lot-no-goods")
            } else {
                lotNote(Words.Lots.holding(goods, own: state.mats[goods], free: state.free))
                    .accessibilityIdentifier("museum-lot-holding")
                restockButtons(able)
                if state.free > 0 { lotNote(Words.Lots.restockOrder(goods)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 補一份，和一次補到放得下、手上也有的那麼多。兩顆都寫明幾份，按下去用掉多少看得到。
    private func restockButtons(_ able: Int) -> some View {
        HStack(spacing: Gap.group) {
            restockButton(1, id: "museum-lot-restock-one")
            if able > 1 { restockButton(able, id: "museum-lot-restock-all") }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.top, Gap.tight)
    }

    private func restockButton(_ items: Int, id: String) -> some View {
        Button {
            actions.restock(items)
        } label: {
            MuseumSoftLabel(title: Words.Lots.restock(items), fills: true)
        }
        .buttonStyle(.press)
        .accessibilityLabel(Words.Lots.restockSpoken(lot.kind, items: items))
        .accessibilityIdentifier(id)
    }

    // MARK: 升級

    private var upgradeCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            lotTitle(Words.Lots.upgradeTitle)
            if let price = MuseumRules.lotUpgradePrice(at: hall, state: state) {
                nextUp(level: lot.level + 1, price: price)
            } else {
                lotNote(Words.Lots.top)
                    .accessibilityIdentifier("museum-lot-top")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    @ViewBuilder
    private func nextUp(level: Int, price: MuseumPrice) -> some View {
        let canUpgrade = MuseumRules.canUpgradeLot(at: hall, state: state)
        let shortTickets = max(0, price.tickets - state.tickets)
        let shortMaterials = MuseumRules.payment(price.materials, of: nil, from: state).short
        lotLine(Words.Lots.next(level, MuseumLotFacts.upgradeEffect(lot.kind, level: level)))
            .accessibilityIdentifier("museum-lot-next")
        lotNote(Words.Costs.price(price))
        Button {
            actions.upgrade()
        } label: {
            MuseumSoftLabel(
                title: canUpgrade
                    ? Words.Costs.upgrade(level)
                    : Words.Costs.short(materials: shortMaterials, tickets: shortTickets),
                fills: true
            )
        }
        .buttonStyle(.press)
        .disabled(!canUpgrade)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.top, Gap.tight)
        .accessibilityLabel(
            canUpgrade
                ? Words.Lots.upgradeSpoken(lot.kind, level: level, price: price)
                : Words.Costs.short(materials: shortMaterials, tickets: shortTickets)
        )
        .accessibilityIdentifier("museum-lot-upgrade")
        if shortTickets > 0, state.due > 0 {
            lotNote(Words.Takeover.collectFirst(state.due))
        }
    }

    // MARK: 改蓋

    private var changeCard: some View {
        let tickets = MuseumRules.lotChangeTickets(at: hall, state: state) ?? 0
        let short = max(0, tickets - state.tickets)
        return VStack(alignment: .leading, spacing: Gap.item) {
            lotTitle(Words.Lots.changeTitle)
            lotNote(Words.Lots.changeNote(tickets: tickets, isShop: lot.kind.isShop))
            HStack(spacing: Gap.group) {
                ForEach(MuseumLotKind.allCases.filter { $0 != lot.kind }, id: \.self) { kind in
                    Button {
                        Haptics.selected()
                        pending = kind
                    } label: {
                        MuseumSoftLabel(title: Words.Lots.changeTo(kind), fills: true)
                    }
                    .buttonStyle(.press)
                    .disabled(!MuseumRules.canChangeLot(to: kind, at: hall, state: state))
                    .accessibilityIdentifier("museum-lot-change-\(kind.rawValue)")
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.top, Gap.tight)
            if short > 0 {
                lotNote(Words.Lots.changeShort(short))
                if state.due > 0 { lotNote(Words.Takeover.collectFirst(state.due)) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 確認那一句：付幾張、等級留著、剩的貨退回，再加新的那一種做什麼。
    private func changeBody(_ kind: MuseumLotKind) -> String {
        Words.Lots.changeBody(
            tickets: MuseumRules.lotChangeTickets(at: hall, state: state) ?? 0, level: lot.level,
            refund: MuseumRules.lotRefund(at: hall, state: state), goods: lot.kind.goods,
            effect: Words.Lots.name(kind) + "：" + MuseumLotFacts.lines(kind, level: lot.level).joined(separator: "，") + "。"
        )
    }

    // MARK: 字

    private func lotTitle(_ text: String) -> some View {
        Text(text)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func lotLine(_ text: String) -> some View {
        Text(text)
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func lotNote(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - 一列

/// 一間館的空地現在怎麼樣，點了開它的視窗。設施視窗裡那一區和立體畫面開不了時的清單都用這個。
struct MuseumLotRow: View {
    let state: MuseumState
    let hall: Int
    let action: () -> Void

    var body: some View {
        let lot = state.lot(at: hall)
        let words = detail(lot)
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumLotIcon(kind: lot?.kind, size: Theme.Part.lotIconSmall)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Words.Museum.hall(hall))
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                    Text(words)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
                if let mark = mark(lot) { mark }
                Image(systemName: "chevron.right")
                    .font(Typo.footnote.font.weight(.semibold))
                    .foregroundStyle(Theme.tertiaryText)
                    .accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, Gap.item)
            .frame(minHeight: Metric.row)
            .contentShape(Rectangle())
        }
        .buttonStyle(.row)
        .accessibilityLabel(Words.Lots.rowSpoken(hall: hall, detail: spoken(lot, words)))
        .accessibilityIdentifier("museum-lot-row-\(hall)")
    }

    private func detail(_ lot: MuseumLot?) -> String {
        guard let lot else {
            return MuseumRules.lotsAreOpen(state)
                ? Words.Lots.rowEmpty
                : Words.Lots.lockedShort(need: MuseumParams.standard.costFromTanks)
        }
        guard lot.kind.isShop else { return Words.Lots.nameLevel(lot.kind, level: lot.level) }
        return Words.Lots.rowShop(
            lot.kind, level: lot.level, items: MuseumLotFacts.items(lot), room: MuseumLotFacts.room(lot)
        )
    }

    /// 右邊的小標：空地蓋得起、店沒貨才有。沒貨但採購員開館那天會補，就寫採購員會補。
    private func mark(_ lot: MuseumLot?) -> MuseumTag? {
        if let lot {
            guard lot.kind.isShop, lot.stock <= 0 else { return nil }
            return buyerRestocks ? MuseumTag(Words.Staff.buyerWill, .plain) : MuseumTag(Words.Lots.noStock, .warn)
        }
        return MuseumRules.canBuildLot(at: hall, state: state) ? MuseumTag(Words.Lots.rowCanBuild, .good) : nil
    }

    private func spoken(_ lot: MuseumLot?, _ detail: String) -> String {
        if let lot {
            guard lot.kind.isShop, lot.stock <= 0 else { return detail }
            return detail + "，" + (buyerRestocks ? Words.Staff.buyerWill : Words.Lots.noStock)
        }
        return MuseumRules.canBuildLot(at: hall, state: state) ? Words.Lots.rowCanBuild : detail
    }

    private var buyerRestocks: Bool {
        let plan = MuseumRules.buyerPlan(state)
        return plan.indices.contains(hall) && plan[hall] > 0
    }
}
