import FinanceCore
import SwiftUI

// 修缸和變大共用的一塊：這次付什麼、還差什麼、去哪裡拿、要不要拿自選材料補。
// 自選材料要玩家自己選才補（多米 2026-12-25）：平常只算同一種材料，按了「用自選材料補」才算自選的。
// 別種材料不會自動拿去換（2026-12-27）：要換到資源列的「換材料」自己換（MuseumSwapSheet）。

extension Theme.Part {
    /// 選到的那張卡外面那一圈。
    static let hallPickLine: CGFloat = 2
}

/// 一次要付的東西，算好「只用同一種」和「拿別的補」兩種。
struct MuseumBill {
    let kind: MuseumKind
    let price: MuseumPrice
    /// 只用同一種材料。
    let own: MuseumPayment
    /// 手上的 kind 有幾份。
    let held: Int
    let ticketsShort: Int
    /// 同一種不夠，拿自選材料補得起。補了還是不夠、或門票不夠時是 nil。
    let offer: MuseumPayment?

    init(_ price: MuseumPrice, of kind: MuseumKind, state: MuseumState) {
        let own = MuseumRules.payment(price.materials, of: kind, from: state, fills: false)
        let filled = MuseumRules.payment(price.materials, of: kind, from: state, fills: true)
        let ticketsShort = max(0, price.tickets - state.tickets)
        self.kind = kind
        self.price = price
        self.own = own
        self.held = state.mats[kind]
        self.ticketsShort = ticketsShort
        offer = own.short > 0 && filled.short == 0 && ticketsShort == 0 ? filled : nil
    }

    /// 玩家選了要補，而且真的要補才付得起。
    func usesFill(_ isChosen: Bool) -> Bool { isChosen && offer != nil }

    /// 照現在選的付得起就是會怎麼扣，付不起是 nil。
    func payment(fills isChosen: Bool) -> MuseumPayment? {
        if isChosen, let offer { return offer }
        return own.short == 0 && ticketsShort == 0 ? own : nil
    }

    /// 還差什麼、去哪裡拿，一樣一句。選了要補，材料那句就不寫。
    func needs(fills isChosen: Bool) -> [String] {
        var lines: [String] = []
        if own.short > 0, !usesFill(isChosen) { lines.append(Words.MuseumNeeds.short(own.short, of: kind)) }
        if ticketsShort > 0 { lines.append(Words.MuseumNeeds.ticketsShort(ticketsShort)) }
        return lines
    }
}

/// 帳單那一塊。付得起寫「這次付」，付不起寫還差什麼；補得起時多一顆自己按的「用自選材料補」。
struct MuseumBillBox: View {
    let bill: MuseumBill
    @Binding var fills: Bool
    /// 補的那一顆的 accessibilityIdentifier。
    let fillID: String

    var body: some View {
        VStack(alignment: .leading, spacing: Gap.item) {
            if let payment = bill.payment(fills: fills) {
                MuseumPayLine(plan: payment, tickets: bill.price.tickets)
            }
            ForEach(bill.needs(fills: fills), id: \.self) { line in
                Text(line)
                    .font(Typo.subheadline.font.monospacedDigit())
                    .foregroundStyle(Theme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let offer = bill.offer { fillButton(offer) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Gap.group)
        .background(Theme.background, in: .rect(cornerRadius: Theme.keyRadius, style: .continuous))
    }

    private func fillButton(_ offer: MuseumPayment) -> some View {
        Button {
            Haptics.selected()
            fills.toggle()
        } label: {
            HStack(spacing: Gap.item) {
                MuseumPickMark(isOn: fills)
                Text(Words.MuseumNeeds.fill(offer, of: bill.kind))
                    .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Theme.accent)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.press)
        .accessibilityAddTraits(fills ? .isSelected : [])
        .accessibilityIdentifier(fillID)
    }
}

/// 「這次付 海藻 4、自選材料 2、門票 10」，用圖示。
struct MuseumPayLine: View {
    let plan: MuseumPayment
    let tickets: Int

    var body: some View {
        MuseumFlow(spacing: Gap.group) {
            Text(Words.MuseumNeeds.pay)
                .font(Typo.subheadline.font)
                .foregroundStyle(Theme.secondaryText)
                .frame(minHeight: Theme.Part.hallIcon)
            ForEach(MuseumKind.allCases.filter { plan.use[$0] > 0 }, id: \.self) { kind in
                amount(plan.use[kind]) { MuseumMaterialIcon(kind, size: Theme.Part.hallIcon) }
            }
            if plan.free > 0 {
                amount(plan.free) { MuseumMaterialIcon(nil, size: Theme.Part.hallIcon) }
            }
            amount(tickets) { MuseumTicketIcon(size: Theme.Part.hallIcon) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Words.MuseumNeeds.spokenPay(plan, tickets: tickets))
        .accessibilityIdentifier("museum-pay")
    }

    private func amount<Icon: View>(_ count: Int, @ViewBuilder icon: () -> Icon) -> some View {
        HStack(spacing: Gap.tight) {
            icon()
            Text(Money.grouped(count))
                .font(Typo.headline.font.monospacedDigit())
                .foregroundStyle(Theme.primaryText)
        }
        .frame(minHeight: Theme.Part.hallIcon)
    }
}

/// 選了沒有的圓圈。
struct MuseumPickMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(Typo.title2.font)
            .foregroundStyle(isOn ? Theme.accent : Theme.tertiaryText)
            .accessibilityHidden(true)
    }
}

/// 一張可以選的白卡，選到的外面多一圈。
struct MuseumPickCard: ViewModifier {
    let isPicked: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Gap.cardPad)
            .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay {
                if isPicked {
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: Theme.Part.hallPickLine)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// 視窗最下面固定的一塊：細線、一句話、金黃的主按鈕。
struct MuseumSheetFoot: View {
    var note: String?
    let title: String
    let id: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            RowDivider()
            VStack(spacing: Gap.item) {
                if let note {
                    Text(note)
                        .font(Typo.subheadline.font.monospacedDigit())
                        .foregroundStyle(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(action: action) { MuseumMainLabel(title: title) }
                    .buttonStyle(.press)
                    .accessibilityIdentifier(id)
            }
            .padding(.horizontal, Gap.screenMargin)
            .padding(.vertical, Gap.group)
        }
        .background(Theme.background)
        // 再大的話這一塊會把上面的清單擠光。
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}
