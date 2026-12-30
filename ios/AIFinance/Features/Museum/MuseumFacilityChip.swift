import FinanceCore
import SwiftUI

extension Theme.Part {
    /// 館上面那一條「下一樣設施」的進度條，最窄和平常多寬。
    static let facilityBarMin: CGFloat = 32
    static let facilityBar: CGFloat = 64
}

/// 館上面那一條現在要說哪一件事。一次只說一件，照這個順序：
///   1. 有店沒貨、手上又有貨可以補：補一下就好的事先說，補完這一條就換下一件，不會一直停在這裡。
///      手上沒貨可補就不提，免得玩家什麼都做不了還一直被提醒。採購員開館那天會補的那幾間也不提。
///   2. 下一樣（MuseumGoal.nextSide）：空地能蓋沒蓋的先，不然是設施、空地升級、請人和培訓裡最便宜的。
enum MuseumSideHint: Equatable {
    /// 第幾館的店沒貨了，手上有貨可以補。
    case restock(hall: Int, kind: MuseumLotKind)
    /// 下一樣。isReady 是手上的門票和材料現在就夠（等著收的門票不算，要先收）。
    case goal(MuseumSideGoal, isReady: Bool)
    /// 設施和空地都做到底了。
    case done

    static func current(_ state: MuseumState) -> MuseumSideHint {
        let buyer = MuseumRules.buyerPlan(state)
        for hall in state.lots.indices {
            guard let lot = state.lots[hall], lot.kind.isShop, lot.stock <= 0,
                  MuseumRules.restockable(at: hall, state: state) > 0 else { continue }
            if buyer.indices.contains(hall), buyer[hall] > 0 { continue }
            return .restock(hall: hall, kind: lot.kind)
        }
        guard let goal = MuseumGoal.nextSide(state) else { return .done }
        return .goal(goal, isReady: isReady(goal, state))
    }

    private static func isReady(_ goal: MuseumSideGoal, _ state: MuseumState) -> Bool {
        switch goal {
        case let .facility(next):
            return MuseumRules.canUpgradeFacility(next.facility, state: state)
        case let .lot(next):
            return next.kind == nil
                ? MuseumRules.canBuildLot(at: next.hall, state: state)
                : MuseumRules.canUpgradeLot(at: next.hall, state: state)
        case let .staff(next):
            return next.isHire
                ? MuseumRules.canHire(next.kind, state: state)
                : MuseumRules.canTrain(next.kind, state: state)
        }
    }

    /// 現在按進去就有事可以做，掛小紅點。
    var isActionable: Bool {
        switch self {
        case .restock: true
        case let .goal(_, isReady): isReady
        case .done: false
        }
    }
}

/// 館上面第三排：下一樣（設施、空地或員工）還差多少，按下去直接開那一樣的視窗；整個設施視窗從旁邊的小圓鈕進去。
/// 修缸、開館是主線，寫在下面那張今天卡；這一條是旁邊的目標，兩邊不重複。
/// 夠了就改寫「可以升了」「有空地可以蓋」，掛小紅點；有店沒貨又補得了，先說這個。
/// 都做到底了只剩「設施」兩個字，還是按得進去。
struct MuseumFacilityChip: View {
    let state: MuseumState
    let action: () -> Void

    /// 剛開始、只有留下來的那一缸時先不出現，畫面上少一樣東西。自己布置過一個缸、或升過設施才有。
    static func isShown(_ state: MuseumState) -> Bool {
        state.tankCount >= 2 || state.boothLevel > 0 || state.filterLevel > 0
    }

    var body: some View {
        let hint = MuseumSideHint.current(state)
        Button(action: action) {
            label(hint)
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .overlay(alignment: .topTrailing) {
            if hint.isActionable { AchievementDot().allowsHitTesting(false) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(spoken(hint))
        .accessibilityIdentifier("museum-facility")
    }

    @ViewBuilder
    private func label(_ hint: MuseumSideHint) -> some View {
        switch hint {
        case let .restock(_, kind):
            ready("shippingbox.fill", Words.Lots.chipRestock(kind))
        case let .goal(goal, isReady):
            if isReady {
                ready("arrow.up.circle.fill", readyTitle(goal))
            } else {
                progress(goal)
            }
        case .done:
            HStack(spacing: Gap.item) {
                icon("wrench.and.screwdriver.fill")
                title(Words.Costs.title)
                chevron
            }
        }
    }

    private func ready(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: Gap.item) {
            icon(symbol)
            title(text)
            Spacer(minLength: Gap.item)
            chevron
        }
    }

    /// 放不下先拿掉進度條，再不行只留名字。
    private func progress(_ goal: MuseumSideGoal) -> some View {
        let name = nextTitle(goal)
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Gap.item) {
                icon("wrench.and.screwdriver.fill")
                title(name)
                bar(goal)
                figure(goal)
            }
            HStack(spacing: Gap.item) {
                icon("wrench.and.screwdriver.fill")
                title(name)
                Spacer(minLength: Gap.item)
                figure(goal)
            }
            HStack(spacing: Gap.item) {
                icon("wrench.and.screwdriver.fill")
                title(name)
                Spacer(minLength: Gap.item)
                chevron
            }
        }
    }

    /// 「下一樣：售票亭 2 級」「下一樣：珊瑚館的空地」「下一樣：紀念品店 2 級」
    private func nextTitle(_ goal: MuseumSideGoal) -> String {
        switch goal {
        case let .facility(next):
            return Words.Costs.chipNext(next.facility, level: next.level)
        case let .lot(next):
            guard let kind = next.kind else { return Words.Lots.chipNextBuild(next.hall) }
            return Words.Lots.chipNextUpgrade(kind, level: next.level)
        case let .staff(next):
            return Words.Staff.chipNext(next.kind, level: next.level)
        }
    }

    /// 「售票亭可以升 2 級了」「珊瑚館有空地可以蓋」「紀念品店可以升 2 級了」
    private func readyTitle(_ goal: MuseumSideGoal) -> String {
        switch goal {
        case let .facility(next):
            return Words.Costs.chipReady(next.facility, level: next.level)
        case let .lot(next):
            guard let kind = next.kind else { return Words.Lots.chipBuildReady(next.hall) }
            return Words.Lots.chipUpgradeReady(kind, level: next.level)
        case let .staff(next):
            return Words.Staff.chipReady(next.kind, level: next.level)
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(Typo.subheadline.font.weight(.semibold))
            .foregroundStyle(Theme.accent)
            .accessibilityHidden(true)
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(Theme.primaryText)
            .lineLimit(1)
            .fixedSize()
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(Typo.caption.font.weight(.semibold))
            .foregroundStyle(Theme.tertiaryText)
            .accessibilityHidden(true)
    }

    /// 門票夠了、只差材料，就寫材料還差幾份。
    private func figure(_ goal: MuseumSideGoal) -> some View {
        Text(
            goal.shortTickets == 0 && goal.shortMaterials > 0
                ? Words.Costs.chipMaterials(goal.shortMaterials)
                : Words.Costs.chipTickets(min(goal.tickets, goal.price.tickets), goal.price.tickets)
        )
        .font(Typo.subheadline.font.monospacedDigit())
        .foregroundStyle(Theme.secondaryText)
        .lineLimit(1)
        .fixedSize()
    }

    private func bar(_ goal: MuseumSideGoal) -> some View {
        let need = goal.price.tickets
        let part = need > 0 ? min(1, CGFloat(goal.tickets) / CGFloat(need)) : 1
        return Capsule()
            .fill(Theme.disabled)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule()
                        .fill(goal.shortTickets == 0 ? Theme.income : Theme.accent)
                        .frame(width: geo.size.width * part)
                }
            }
            .frame(
                minWidth: Theme.Part.facilityBarMin, idealWidth: Theme.Part.facilityBar, maxWidth: .infinity,
                minHeight: Theme.Part.hallBar, maxHeight: Theme.Part.hallBar
            )
            .accessibilityHidden(true)
    }

    private func spoken(_ hint: MuseumSideHint) -> String {
        switch hint {
        case let .restock(_, kind):
            return Words.Lots.chipRestock(kind)
        case let .goal(goal, isReady):
            if isReady { return readyTitle(goal) }
            return Words.Lots.chipSpoken(
                nextTitle(goal), now: goal.tickets, need: goal.price.tickets, materials: goal.shortMaterials
            )
        case .done:
            return Words.Costs.title
        }
    }
}
