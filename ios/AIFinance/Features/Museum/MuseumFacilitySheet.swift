import FinanceCore
import SwiftUI

// 設施：館上面那一條按下去的視窗。上面一張今天的門票怎麼算（有開銷之後才有），再來各館的空地、員工，最下面一張售票亭和過濾機房。
// 規則在 FinanceCore 的 MuseumCosts、MuseumFacility、MuseumLots、MuseumStaff，這裡只畫。
// 空地自己的視窗在 MuseumLotSheet.swift，員工那一區和視窗在 MuseumStaffSheet.swift。

/// 今天的門票：賣幾張、店裡賣幾張、扣飼料、扣水電、扣薪水、實收幾張。照現在的樣子算，跟換日用的是同一份。
/// 售票員、導覽員多賣的算在「門票」那一行裡，不另外列。
struct MuseumBillCard: View {
    let bill: FinanceCore.MuseumBill
    /// 今天記過了（或按過「今天沒花錢」），館有開。
    let hasRecorded: Bool
    /// 空地上蓋了東西才多「店裡賣的」那一行。幾間店合成一行，五間館也不會長到要捲。
    var showsShop = false
    /// 有員工在職才多「薪水」那一行。
    var showsSalary = false

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.Costs.billTitle)
                    .font(Typo.title3.font)
                    .foregroundStyle(Theme.primaryText)
                    .accessibilityAddTraits(.isHeader)
                note(hasRecorded ? Words.Costs.billOpen : Words.Costs.billClosed)
            }
            VStack(spacing: 0) {
                row(Words.Costs.sold, showsShop ? bill.tickets : bill.gross, id: "museum-bill-sold")
                RowDivider()
                if showsShop {
                    row(Words.Lots.billShop, bill.shop, id: "museum-bill-shop")
                    RowDivider()
                }
                row(Words.Costs.feed, bill.feed, isCost: true, id: "museum-bill-feed")
                RowDivider()
                row(Words.Costs.power, bill.power, isCost: true, id: "museum-bill-power")
                RowDivider()
                if showsSalary {
                    row(Words.Staff.billSalary, bill.salary, isCost: true, id: "museum-bill-salary")
                    RowDivider()
                }
                row(Words.Costs.net, bill.net, isTotal: true, id: "museum-bill-net")
            }
            note(bill.waived > 0 ? Words.Costs.waived : Words.Costs.billNote)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-bill")
    }

    private func row(_ name: String, _ count: Int, isCost: Bool = false, isTotal: Bool = false, id: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Gap.item) {
            Text(name)
                .font(isTotal ? Typo.headline.font : Typo.body.font)
                .foregroundStyle(Theme.primaryText)
            Spacer(minLength: Gap.item)
            Text(isCost ? Words.Costs.minus(count) : Words.Costs.tickets(count))
                .font((isTotal ? Typo.headline.font : Typo.body.font).monospacedDigit())
                .foregroundStyle(isCost ? Theme.secondaryText : Theme.primaryText)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.vertical, Gap.group)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.Costs.rowSpoken(name, count, isCost: isCost))
        .accessibilityIdentifier(id)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font)
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// 售票亭、過濾機房：現在幾級、這一級和下一級的效果、要多少、升級。不夠時按鈕寫還差多少，不能按。
struct MuseumFacilityCard: View {
    let state: MuseumState
    let onUpgrade: (MuseumFacility) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 飼料間、導覽板、繁殖室、表演池的規則寫好了，畫面還沒接，這裡先只列原本兩樣。
            ForEach(Array([MuseumFacility.booth, .filter].enumerated()), id: \.element) { index, facility in
                if index > 0 { RowDivider() }
                row(facility)
                    .padding(.top, index > 0 ? Gap.group : 0)
                    .padding(.bottom, Gap.group)
            }
            Text(Words.Costs.materialsNote)
                .font(Typo.footnote.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func row(_ facility: MuseumFacility) -> some View {
        let level = state.level(of: facility)
        let percent = MuseumRules.facilityPercent(facility, state: state)
        return VStack(alignment: .leading, spacing: Gap.item) {
            head(facility, level: level)
            if level > 0 {
                line(Words.Costs.now(facility, percent: percent))
                    .accessibilityIdentifier("museum-facility-\(facility.rawValue)-now")
            }
            if let price = MuseumRules.facilityPrice(facility, state: state) {
                if facility == .filter, MuseumCosts.power(state, filterLevel: 0) == 0 {
                    note(Words.Costs.filterIdle)
                        .accessibilityIdentifier("museum-facility-\(facility.rawValue)-idle")
                } else {
                    nextUp(facility, level: level + 1, price: price)
                }
            }
        }
    }

    /// 名字和幾級。字放大到一排放不下就上下排。
    private func head(_ facility: MuseumFacility, level: Int) -> some View {
        let isTop = MuseumRules.facilityPrice(facility, state: state) == nil
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: Gap.item) {
                name(facility)
                Spacer(minLength: Gap.item)
                tag(facility, level: level, isTop: isTop)
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                name(facility)
                tag(facility, level: level, isTop: isTop)
            }
        }
    }

    private func name(_ facility: MuseumFacility) -> some View {
        Text(Words.Costs.facility(facility))
            .font(Typo.title3.font)
            .foregroundStyle(Theme.primaryText)
            .accessibilityAddTraits(.isHeader)
    }

    private func tag(_ facility: MuseumFacility, level: Int, isTop: Bool) -> some View {
        MuseumTag(
            isTop ? Words.Costs.top : level > 0 ? Words.Costs.level(level) : Words.Costs.notYet,
            isTop ? .good : .plain
        )
            .accessibilityIdentifier("museum-facility-\(facility.rawValue)-level")
    }

    /// 下一級換到什麼、要多少、按鈕。
    private func nextUp(_ facility: MuseumFacility, level: Int, price: MuseumPrice) -> some View {
        let canUpgrade = MuseumRules.canUpgradeFacility(facility, state: state)
        let shortTickets = max(0, price.tickets - state.tickets)
        let shortMaterials = MuseumRules.payment(price.materials, of: nil, from: state).short
        return VStack(alignment: .leading, spacing: Gap.item) {
            line(Words.Costs.next(facility, level: level, percent: MuseumParams.standard.percent(of: facility, level: level)))
            if facility == .filter {
                line(
                    Words.Costs.powerChange(
                        now: MuseumCosts.power(state), after: MuseumCosts.power(state, filterLevel: level)
                    )
                )
                .accessibilityIdentifier("museum-facility-filter-power")
            }
            note(Words.Costs.price(price))
            Button {
                onUpgrade(facility)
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
                    ? Words.Costs.upgradeSpoken(facility, level: level, price: price)
                    : Words.Costs.short(materials: shortMaterials, tickets: shortTickets)
            )
            .accessibilityIdentifier("museum-facility-\(facility.rawValue)-go")
            // 只認手上的門票，等著收的要先收。
            if shortTickets > 0, state.due > 0 {
                note(Words.Takeover.collectFirst(state.due))
            }
        }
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
}

/// 各館的空地：一間館一列，寫蓋了什麼、有沒有貨，點了開那塊空地的視窗。不靠立體畫面也到得了。
struct MuseumLotsCard: View {
    let state: MuseumState
    let onOpen: (Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Lots.cardTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text(Words.Lots.cardNote)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(state.lots.indices, id: \.self) { hall in
                    if hall > 0 { RowDivider() }
                    MuseumLotRow(state: state, hall: hall) { onOpen(hall) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-lots")
    }
}

// MARK: - 視窗

/// 按館上面那一條開的視窗。said 是剛升級完那一句：館上面那一句被視窗蓋住，所以這裡自己再寫一次。
/// 點空地那一列，在這個視窗上面再開空地的視窗；關掉回到這裡。
struct MuseumFacilitySheet: View {
    let state: MuseumState
    let guest: MuseumGuest
    let hasRecorded: Bool
    let said: String?
    /// 換日後員工做了什麼那一句，今天才有。
    var staffReport: String?
    /// 一打開就捲到員工那一區（館上面那一條說的是員工的事）。
    var startsAtStaff = false
    let onUpgrade: (MuseumFacility) -> Void
    /// 第幾館的空地要做的事，第二個是關掉空地視窗。
    let lotActions: (Int, @escaping () -> Void) -> MuseumLotActions
    /// 哪一位員工要做的事，第二個是關掉員工視窗。
    let staffActions: (MuseumStaffKind, @escaping () -> Void) -> MuseumStaffActions
    let onClose: () -> Void

    @State private var lot: MuseumLotPick?
    @State private var staff: MuseumStaffPick?

    private static let staffAnchor = "museum-staff-anchor"

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(title: Words.Costs.title, closeID: "museum-facility-close", onClose: onClose)
            ScrollViewReader { proxy in
                ScrollView { cards }
                    .scrollBounceBehavior(.basedOnSize)
                    .task {
                        guard startsAtStaff else { return }
                        // 視窗還在往上升的時候捲不一定捲得動（第一輪只捲一次，停在最上面），所以隔一下再捲，一共三次。
                        for _ in 0..<3 {
                            proxy.scrollTo(Self.staffAnchor, anchor: .top)
                            try? await Task.sleep(for: Motion.hallIntroPoll)
                            if Task.isCancelled { return }
                        }
                    }
            }
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
        .sheet(item: $lot) { pick in
            MuseumLotSheet(
                state: state, hall: pick.hall, guest: guest, hasRecorded: hasRecorded, said: said,
                actions: lotActions(pick.hall) { lot = nil }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
        }
        .sheet(item: $staff) { pick in
            MuseumStaffSheet(state: state, kind: pick.kind, said: said, actions: staffActions(pick.kind) { staff = nil })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(Theme.background)
        }
    }

    private var cards: some View {
        VStack(spacing: Gap.section) {
            // 還沒有開銷的人不用看一排 0。
            if MuseumCosts.isCharging(state) {
                MuseumBillCard(
                    bill: MuseumIncome.bill(state, guest: guest), hasRecorded: hasRecorded,
                    showsShop: state.lots.contains(where: { $0 != nil }),
                    showsSalary: MuseumCosts.salary(state) > 0
                )
            }
            MuseumLotsCard(state: state) { hall in
                Haptics.selected()
                lot = MuseumLotPick(hall: hall)
            }
            MuseumStaffCard(state: state, report: staffReport) { kind in
                Haptics.selected()
                staff = MuseumStaffPick(kind: kind)
            }
            .id(Self.staffAnchor)
            MuseumFacilityCard(state: state, onUpgrade: onUpgrade)
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
        .padding(.bottom, Gap.section)
    }

    @ViewBuilder private var saidView: some View {
        // 空地、員工的視窗開著時由它自己寫，這裡不重複。
        if let said, lot == nil, staff == nil {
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
                .accessibilityIdentifier("museum-facility-note")
        }
    }
}
