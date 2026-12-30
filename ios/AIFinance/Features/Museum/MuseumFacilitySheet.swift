import FinanceCore
import SwiftUI

// 設施：整個設施的視窗。上面一張今天的門票怎麼算（有開銷之後才有），再來各館的空地、員工，最下面全館的設施一樣一列。
// 規則在 FinanceCore 的 MuseumCosts、MuseumFacility、MuseumLots、MuseumStaff、MuseumLate，這裡只畫。
// 空地的視窗在 MuseumLotSheet.swift，員工在 MuseumStaffSheet.swift，一樣設施的視窗在 MuseumFacilityDetail.swift。

/// 今天的門票：賣幾張、店裡賣幾張、扣飼料、扣水電、扣薪水、實收幾張。照現在的樣子算，跟換日用的是同一份。
/// 售票員、導覽員、導覽板多賣的算在「門票」那一行裡（導覽板的在下面註一句）；特展多賣的另外一行。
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
                // 特展多賣的另外一行，門票那一行就不含它；幾行加起來還是實收。
                row(Words.Costs.sold, (showsShop ? bill.tickets : bill.gross) - bill.takings.show, id: "museum-bill-sold")
                RowDivider()
                if bill.takings.show > 0 {
                    row(Words.Late.billShow, bill.takings.show, id: "museum-bill-show")
                    RowDivider()
                }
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
            if bill.takings.board > 0 {
                note(Words.Late.billBoard(bill.takings.board))
                    .accessibilityIdentifier("museum-bill-board")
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

/// 全館的設施：六樣一樣一列（圖示、名字、幾級或還不能蓋的原因、一句效果、買得起時的小標），點了開那一樣的視窗。
struct MuseumFacilityListCard: View {
    let state: MuseumState
    let onOpen: (MuseumFacility) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Late.cardTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            Text(Words.Late.cardNote)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 0) {
                ForEach(Array(MuseumFacility.allCases.enumerated()), id: \.element) { index, facility in
                    if index > 0 { RowDivider() }
                    MuseumFacilityRow(state: state, facility: facility) { onOpen(facility) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-facilities")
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

/// 設施視窗要的幾樣今天的事，MuseumView 算好一起給。
struct MuseumFacilityToday {
    /// 今天的結算單，照日期算（特展日也算進去）。
    let bill: FinanceCore.MuseumBill
    let show: MuseumShowStatus
    /// 今天記過了（或按過「今天沒花錢」），館有開。
    let hasRecorded: Bool
}

/// 整個設施的視窗：今天的門票、空地、員工、全館的設施。said 是剛做完那一句：館上面那一句被視窗蓋住，所以這裡自己再寫一次。
/// 點哪一列，就在這個視窗上面再開那一樣的視窗；關掉回到這裡。
struct MuseumFacilitySheet: View {
    let state: MuseumState
    let guest: MuseumGuest
    let today: MuseumFacilityToday
    let said: String?
    /// 換日後員工做了什麼那一句，今天才有。
    var staffReport: String?
    /// 員工那一區排最上面（從「看員工」進來的時候）。
    var staffFirst = false
    /// 第幾館的空地要做的事，第二個是關掉空地視窗。
    let lotActions: (Int, @escaping () -> Void) -> MuseumLotActions
    /// 哪一位員工要做的事，第二個是關掉員工視窗。
    let staffActions: (MuseumStaffKind, @escaping () -> Void) -> MuseumStaffActions
    /// 哪一樣設施要做的事，第二個是關掉設施視窗。
    let facilityActions: (MuseumFacility, @escaping () -> Void) -> MuseumFacilityActions
    let onClose: () -> Void

    @State private var lot: MuseumLotPick?
    @State private var staff: MuseumStaffPick?
    @State private var facility: MuseumFacilityPick?

    var body: some View {
        VStack(spacing: 0) {
            MuseumSheetHead(title: Words.Costs.title, closeID: "museum-facility-close", onClose: onClose)
            ScrollView { cards }
                .scrollBounceBehavior(.basedOnSize)
        }
        .background(Theme.background.ignoresSafeArea())
        .overlay(alignment: .bottom) { saidView }
        .sheet(item: $lot) { pick in
            MuseumLotSheet(
                state: state, hall: pick.hall, guest: guest, hasRecorded: today.hasRecorded, said: said,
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
        .sheet(item: $facility) { pick in
            MuseumFacilityDetailSheet(
                state: state, facility: pick.facility, bill: today.bill, show: today.show, said: said,
                actions: facilityActions(pick.facility) { facility = nil }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
        }
    }

    private var cards: some View {
        VStack(spacing: Gap.section) {
            if staffFirst { staffCard }
            // 還沒有開銷的人不用看一排 0。
            if MuseumCosts.isCharging(state) {
                MuseumBillCard(
                    bill: today.bill, hasRecorded: today.hasRecorded,
                    showsShop: state.lots.contains(where: { $0 != nil }),
                    showsSalary: MuseumCosts.salary(state) > 0
                )
            }
            MuseumLotsCard(state: state) { hall in
                Haptics.selected()
                lot = MuseumLotPick(hall: hall)
            }
            if !staffFirst { staffCard }
            MuseumFacilityListCard(state: state) { which in
                Haptics.selected()
                facility = MuseumFacilityPick(facility: which)
            }
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
        .padding(.bottom, Gap.section)
    }

    private var staffCard: some View {
        MuseumStaffCard(state: state, report: staffReport) { kind in
            Haptics.selected()
            staff = MuseumStaffPick(kind: kind)
        }
    }

    @ViewBuilder private var saidView: some View {
        // 空地、員工、設施的視窗開著時由它自己寫，這裡不重複。
        if let said, lot == nil, staff == nil, facility == nil {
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
