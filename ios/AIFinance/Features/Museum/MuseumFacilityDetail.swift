import FinanceCore
import SwiftUI

// 設施（售票亭、過濾機房、飼料間、導覽板、繁殖室、表演池）：設施視窗裡一樣一列，點了開這一樣的視窗。
// 視窗裡是現在的效果、下一級換到什麼、要多少、蓋或升級；繁殖室多一塊小魚（MuseumNurseryCard.swift），表演池多一塊特展。
// 規則在 FinanceCore 的 MuseumFacility、MuseumLate，這裡只畫。字在 Words.Costs、Words.Late。

extension MuseumFacility {
    /// 一開始就在館裡的（售票亭、過濾機房）說「升級」；後面四樣的第一級說「蓋」。
    var isThereFromStart: Bool { self == .booth || self == .filter }
}

/// 開哪一樣設施的視窗。視窗跟著這個走（sheet(item:)）。
struct MuseumFacilityPick: Identifiable, Equatable {
    let facility: MuseumFacility
    var id: String { facility.rawValue }
}

/// 設施視窗按下去要做的事。動作在 MuseumView+Costs.swift。
struct MuseumFacilityActions {
    let upgrade: () -> Void
    /// 繁殖室的第幾隻，放進哪個缸位。
    let placeBaby: (Int, Int) -> Void
    /// 繁殖室的第幾隻收起來。
    let storeBaby: (Int) -> Void
    let close: () -> Void
}

/// 這一週的特展怎麼樣了。
enum MuseumShowStatus: Equatable {
    /// 今天開館了，今天就是特展日。
    case today
    /// 這一週還沒辦，今天開館就是。
    case ifOpen
    /// 辦過了，next 是最快的下一場（yyyy-MM-dd）。
    case done(next: String)

    static func current(_ state: MuseumState, today: String, days: Days, hasRecorded: Bool) -> MuseumShowStatus {
        guard MuseumIncome.isShowDay(today, state: state, days: days) else {
            return .done(next: MuseumIncome.nextShowDay(from: today, state: state, days: days))
        }
        return hasRecorded ? .today : .ifOpen
    }
}

/// 畫面要寫的幾句，從規則換算過來。
enum MuseumFacilityFacts {
    private static let params = MuseumParams.standard

    /// 這一級做到多少。
    static func effect(_ facility: MuseumFacility, level: Int) -> String {
        Words.Costs.effect(
            facility, percent: params.percent(of: facility, level: level), days: params.nurseryDays(level: level)
        )
    }

    /// 小標：幾級、還沒蓋、還不能蓋的原因。
    static func status(_ facility: MuseumFacility, state: MuseumState) -> String {
        let level = state.level(of: facility)
        if level > 0 { return Words.Costs.level(level) }
        guard MuseumRules.facilityIsOpen(facility, state: state) else {
            return facility == .pantry
                ? Words.Late.fromTanks(params.costFromTanks) : Words.Late.fromHall(params.fromHalls(of: facility))
        }
        return facility.isThereFromStart ? Words.Costs.notYet : Words.Costs.notBuilt
    }

    /// 現在就蓋得起、升得起才有的小標。
    static func ready(_ facility: MuseumFacility, state: MuseumState) -> String? {
        guard MuseumRules.canUpgradeFacility(facility, state: state) else { return nil }
        return state.level(of: facility) == 0 && !facility.isThereFromStart ? Words.Late.canBuild : Words.Late.canUpgrade
    }

    /// 清單那一列下面一句：有等級寫現在做到多少，沒有寫它做什麼。
    static func detail(_ facility: MuseumFacility, state: MuseumState) -> String {
        let level = state.level(of: facility)
        return level > 0 ? effect(facility, level: level) : Words.Costs.does(facility)
    }

    /// 還不能蓋的那一句。
    static func locked(_ facility: MuseumFacility, state: MuseumState) -> String {
        facility == .pantry
            ? Words.Late.lockedTanks(need: params.costFromTanks, have: state.tankCount)
            : Words.Late.lockedHalls(need: params.fromHalls(of: facility), have: state.halls)
    }
}

/// 設施的小圖：六樣各一個符號。
struct MuseumFacilityIcon: View {
    let facility: MuseumFacility
    var size: CGFloat = Theme.Part.lotIconSmall

    var body: some View {
        Image(systemName: Self.symbol(facility))
            .font(.system(size: size * Theme.Part.lotIconShare, weight: .semibold))
            .foregroundStyle(Theme.accent)
            .frame(width: size, height: size)
            .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.Part.hallTankRadius, style: .continuous))
            .accessibilityHidden(true)
    }

    static func symbol(_ facility: MuseumFacility) -> String {
        switch facility {
        case .booth: "ticket.fill"
        case .filter: "drop.fill"
        case .pantry: "takeoutbag.and.cup.and.straw.fill"
        case .board: "signpost.right.fill"
        case .nursery: "fish.fill"
        case .pool: "sparkles"
        }
    }
}

/// 一樣設施現在怎麼樣，點了開它的視窗。
struct MuseumFacilityRow: View {
    let state: MuseumState
    let facility: MuseumFacility
    let action: () -> Void

    var body: some View {
        let status = MuseumFacilityFacts.status(facility, state: state)
        let ready = MuseumFacilityFacts.ready(facility, state: state)
        let detail = MuseumFacilityFacts.detail(facility, state: state)
        Button(action: action) {
            HStack(spacing: Gap.group) {
                MuseumFacilityIcon(facility: facility)
                VStack(alignment: .leading, spacing: 2) {
                    MuseumFlow {
                        Text(Words.Costs.facility(facility))
                            .font(Typo.headline.font)
                            .foregroundStyle(Theme.primaryText)
                        MuseumTag(status, .plain)
                        if let ready { MuseumTag(ready, .good) }
                    }
                    Text(detail)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Gap.item)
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
        .accessibilityLabel(
            Words.Late.rowSpoken(facility, status: ready.map { status + "，" + $0 } ?? status, detail: detail)
        )
        .accessibilityIdentifier("museum-facility-row-\(facility.rawValue)")
    }
}

// MARK: - 視窗

/// 點了某一樣設施開的視窗。said 是剛做完那一句：館上面那一句被視窗蓋住，所以這裡自己再寫一次。
struct MuseumFacilityDetailSheet: View {
    let state: MuseumState
    let facility: MuseumFacility
    /// 今天的結算單（照現在的樣子估的）：導覽板、特展今天多賣幾張從這裡拿。
    let bill: FinanceCore.MuseumBill
    let show: MuseumShowStatus
    let said: String?
    let actions: MuseumFacilityActions

    private var level: Int { state.level(of: facility) }
    private var isOpen: Bool { MuseumRules.facilityIsOpen(facility, state: state) }
    private var price: MuseumPrice? { MuseumRules.facilityPrice(facility, state: state) }

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(
                title: Words.Costs.facility(facility), note: Words.Costs.does(facility),
                closeID: "museum-facility-detail-close", onClose: actions.close
            )
            ScrollView {
                VStack(spacing: Gap.section) {
                    statusCard
                    if facility == .nursery, level > 0 {
                        MuseumNurseryCard(state: state, onPlace: actions.placeBaby, onStore: actions.storeBaby)
                    }
                    if facility == .pool { showCard }
                    if isOpen, level > 0 { upgradeCard }
                }
                .padding(.horizontal, Gap.screenMargin)
                .padding(.top, Gap.item)
                .padding(.bottom, Gap.section)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
    }

    // MARK: 現在怎麼樣

    /// 還沒蓋的時候，要多少和那顆按鈕也放在這一張，不另外開一張只有小標的卡。
    private var statusCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            MuseumTag(MuseumFacilityFacts.status(facility, state: state), .plain)
                .accessibilityIdentifier("museum-facility-\(facility.rawValue)-level")
            if !isOpen {
                line(MuseumFacilityFacts.locked(facility, state: state))
                    .accessibilityIdentifier("museum-facility-\(facility.rawValue)-locked")
                note(Words.Costs.next(facility, level: 1, effect: MuseumFacilityFacts.effect(facility, level: 1)))
            } else if level > 0 {
                line(Words.Costs.now(MuseumFacilityFacts.effect(facility, level: level)))
                    .accessibilityIdentifier("museum-facility-\(facility.rawValue)-now")
                extras
            } else {
                nextUp
            }
            if facility == .board { note(Words.Late.boardNote) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 有等級以後才寫的：飼料間跟飼育員怎麼一起省、導覽板今天多賣幾張。
    @ViewBuilder private var extras: some View {
        if facility == .pantry, state.duty(of: .keeper) > 0 {
            note(Words.Late.withKeeper(MuseumCosts.feedCut(state)))
        }
        if facility == .board {
            let extra = bill.takings.board
            note(extra > 0 ? Words.Late.boardToday(extra) : Words.Late.boardNone)
                .accessibilityIdentifier("museum-facility-board-today")
        }
    }

    // MARK: 特展

    private var showCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.Late.showTitle)
            if level > 0 {
                line(showLine).accessibilityIdentifier("museum-show-status")
            }
            note(Words.Late.showRule)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var showLine: String {
        switch show {
        case .today:
            Words.Late.showToday(
                percent: MuseumRules.facilityPercent(.pool, state: state), tickets: bill.takings.show
            )
        case .ifOpen: Words.Late.showIfOpen
        case .done(let next): Words.Late.showDone(next: next)
        }
    }

    // MARK: 蓋、升級

    private var upgradeCard: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            title(Words.Lots.upgradeTitle)
            if price == nil {
                note(Words.Lots.top).accessibilityIdentifier("museum-facility-\(facility.rawValue)-top")
            } else {
                nextUp
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    /// 下一級換到什麼、要多少、按鈕。不夠時按鈕寫還差多少，不能按。
    @ViewBuilder private var nextUp: some View {
        if let price {
            if facility == .filter, MuseumCosts.power(state, filterLevel: 0) == 0 {
                note(Words.Costs.filterIdle)
                    .accessibilityIdentifier("museum-facility-filter-idle")
            } else {
                nextLines(level + 1)
                note(Words.Costs.price(price))
                upgradeButton(level + 1, price)
                note(Words.Costs.materialsNote)
            }
        }
    }

    @ViewBuilder
    private func nextLines(_ next: Int) -> some View {
        line(Words.Costs.next(facility, level: next, effect: MuseumFacilityFacts.effect(facility, level: next)))
            .accessibilityIdentifier("museum-facility-\(facility.rawValue)-next")
        if facility == .filter {
            line(Words.Costs.powerChange(now: MuseumCosts.power(state), after: MuseumCosts.power(state, filterLevel: next)))
                .accessibilityIdentifier("museum-facility-filter-power")
        }
        if facility == .pantry, MuseumCosts.feed(state) > 0 {
            let after = MuseumCosts.feed(state, keeperLevel: state.duty(of: .keeper), pantryLevel: next)
            line(Words.Late.feedChange(now: MuseumCosts.feed(state), after: after, isBuilding: next == 1))
                .accessibilityIdentifier("museum-facility-pantry-feed")
        }
    }

    @ViewBuilder
    private func upgradeButton(_ next: Int, _ price: MuseumPrice) -> some View {
        let canUpgrade = MuseumRules.canUpgradeFacility(facility, state: state)
        // 只認手上的門票，等著收的要先收。
        let shortTickets = max(0, price.tickets - state.tickets)
        let shortMaterials = MuseumRules.payment(price.materials, of: nil, from: state).short
        let short = Words.Costs.short(materials: shortMaterials, tickets: shortTickets)
        Button(action: actions.upgrade) {
            MuseumSoftLabel(title: canUpgrade ? Words.Costs.upgrade(facility, level: next) : short, fills: true)
        }
        .buttonStyle(.press)
        .disabled(!canUpgrade)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.top, Gap.tight)
        .accessibilityLabel(canUpgrade ? Words.Costs.upgradeSpoken(facility, level: next, price: price) : short)
        .accessibilityIdentifier("museum-facility-\(facility.rawValue)-go")
        if shortTickets > 0, state.due > 0 {
            note(Words.Takeover.collectFirst(state.due))
        }
    }

    // MARK: 字

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Typo.body.font.monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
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
                .accessibilityIdentifier("museum-facility-detail-note")
        }
    }
}
