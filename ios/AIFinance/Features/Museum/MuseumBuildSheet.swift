import FinanceCore
import SwiftUI

/// 修缸（程式裡還是叫 build）：壞掉的缸要修成哪一種。四種缸一種一張卡，先選一種，下面一顆金黃的修。
/// 每一種寫現在有幾個；選到的那張攤開寫這次付什麼；材料不夠就寫還差幾份、記哪一類的帳會拿到，
/// 補得起時多一顆自己按的「用自選材料補」。最下面一句稱號的提示。
struct MuseumBuildSheet: View {
    let state: MuseumState
    let site: Int
    /// 第二個是要不要用自選材料補。
    let onBuild: (MuseumKind, Bool) -> Void
    let onClose: () -> Void

    @State private var picked: MuseumKind
    @State private var fills = false

    /// 一打開選的是下一個目標那一種，跟今天卡說的同一缸。
    init(
        state: MuseumState, site: Int, onBuild: @escaping (MuseumKind, Bool) -> Void, onClose: @escaping () -> Void
    ) {
        self.state = state
        self.site = site
        self.onBuild = onBuild
        self.onClose = onClose
        var goal = MuseumKind.food
        if case .build(let kind, _, _, _) = MuseumGoal.next(state) { goal = kind }
        _picked = State(initialValue: goal)
    }

    var body: some View {
        if let price = MuseumRules.buildPrice(at: site, state: state) {
            let bill = MuseumBill(price, of: picked, state: state)
            VStack(spacing: 0) {
                MuseumSheetHead(
                    title: Words.MuseumHall.buildTitle, note: Words.MuseumHall.eachTank(price),
                    closeID: "museum-build-close", onClose: onClose
                )
                ScrollView { list(price) }
                MuseumSheetFoot(title: Words.MuseumHall.spokenBuild(picked), id: "museum-build-go") {
                    onBuild(picked, bill.usesFill(fills))
                }
                .disabled(bill.payment(fills: fills) == nil)
            }
        } else {
            Color.clear
        }
    }

    private func list(_ price: MuseumPrice) -> some View {
        VStack(alignment: .leading, spacing: Gap.group) {
            ForEach(MuseumKind.allCases, id: \.self) { kind in
                MuseumBuildRow(
                    bill: MuseumBill(price, of: kind, state: state),
                    count: MuseumIncome.tankCount(of: kind, state: state),
                    isPicked: kind == picked, fills: $fills
                ) { pick(kind) }
            }
            VStack(alignment: .leading, spacing: Gap.tight) {
                Text(Words.MuseumHall.specHint)
                if let now = Words.MuseumHall.specNow(MuseumIncome.spec(state)) {
                    Text(now).accessibilityIdentifier("museum-build-spec")
                }
                Text(Words.MuseumNeeds.fillHint)
            }
            .font(Typo.footnote.font.monospacedDigit())
            .foregroundStyle(Theme.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Gap.tight)
        }
        .padding(.horizontal, Gap.screenMargin)
        .padding(.top, Gap.item)
        .padding(.bottom, Gap.section)
    }

    /// 換一種就重新選要不要補，不會把上一種的選擇帶過來。
    private func pick(_ kind: MuseumKind) {
        guard kind != picked else { return }
        Haptics.selected()
        picked = kind
        fills = false
    }
}

/// 一種缸：名字、現在有幾個。沒選到的只寫一句：夠不夠、還差幾份。
private struct MuseumBuildRow: View {
    let bill: MuseumBill
    /// 全館現在有幾個這一種的缸。
    let count: Int
    let isPicked: Bool
    @Binding var fills: Bool
    let onPick: () -> Void

    private var line: String {
        if !isPicked, bill.own.short > 0 { return Words.MuseumNeeds.short(bill.own.short, of: bill.kind) }
        return Words.MuseumNeeds.cost(bill.price, of: bill.kind, held: bill.held)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: onPick) {
                MuseumItemRow(title: Words.Museum.tank(bill.kind), lines: [line]) {
                    MuseumTankImage(bill.kind, size: Theme.Part.hallTank)
                        .clipShape(.rect(cornerRadius: Theme.Part.hallTankRadius))
                } badge: {
                    MuseumTag(Words.MuseumHall.tankCount(count), .plain)
                } trailing: {
                    MuseumPickMark(isOn: isPicked)
                }
                .multilineTextAlignment(.leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.press)
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(isPicked ? .isSelected : [])
            .accessibilityIdentifier("museum-build-\(bill.kind.rawValue)")
            if isPicked {
                MuseumBillBox(bill: bill, fills: $fills, fillID: "museum-build-fill")
                    .padding(.bottom, Gap.rowPadV)
            }
        }
        .modifier(MuseumPickCard(isPicked: isPicked))
    }

    private var spoken: String {
        [Words.Museum.tank(bill.kind), Words.MuseumHall.tankCount(count), line].joined(separator: "，")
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
