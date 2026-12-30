import FinanceCore
import SwiftUI

extension Theme.Part {
    /// 館上面那一條「下一樣設施」的進度條，最窄和平常多寬。
    static let facilityBarMin: CGFloat = 32
    static let facilityBar: CGFloat = 64
}

/// 館上面第三排：下一樣設施還差多少（MuseumGoal.nextFacility），按下去開設施的視窗。
/// 修缸、開館是主線，寫在下面那張今天卡；這一條是旁邊的目標，兩邊不重複。
/// 夠了就改寫「可以升了」，掛小紅點。都滿級了只剩「設施」兩個字，還是按得進去。
struct MuseumFacilityChip: View {
    let state: MuseumState
    let action: () -> Void

    /// 剛開始、只有留下來的那一缸時先不出現，畫面上少一樣東西。自己布置過一個缸、或升過設施才有。
    static func isShown(_ state: MuseumState) -> Bool {
        state.tankCount >= 2 || state.boothLevel > 0 || state.filterLevel > 0
    }

    var body: some View {
        let goal = MuseumGoal.nextFacility(state)
        // 夠不夠只認手上的門票：等著收的要先收，按進去才真的升得了。
        let isReady = goal.map { MuseumRules.canUpgradeFacility($0.facility, state: state) } ?? false
        Button(action: action) {
            label(goal, isReady: isReady)
                .padding(.horizontal, Gap.cardPad)
                .frame(minHeight: Metric.touch)
                .modifier(MuseumLifted(fill: Theme.card, shape: .capsule))
                .contentShape(Capsule())
        }
        .buttonStyle(.press)
        .overlay(alignment: .topTrailing) {
            if isReady { AchievementDot().allowsHitTesting(false) }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel(spoken(goal, isReady: isReady))
        .accessibilityIdentifier("museum-facility")
    }

    @ViewBuilder
    private func label(_ goal: MuseumFacilityGoal?, isReady: Bool) -> some View {
        if let goal, isReady {
            HStack(spacing: Gap.item) {
                icon("arrow.up.circle.fill")
                title(Words.Costs.chipReady(goal.facility, level: goal.level))
                Spacer(minLength: Gap.item)
                chevron
            }
        } else if let goal {
            // 放不下先拿掉進度條，再不行只留名字。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Gap.item) {
                    icon("wrench.and.screwdriver.fill")
                    title(Words.Costs.chipNext(goal.facility, level: goal.level))
                    bar(goal)
                    figure(goal)
                }
                HStack(spacing: Gap.item) {
                    icon("wrench.and.screwdriver.fill")
                    title(Words.Costs.chipNext(goal.facility, level: goal.level))
                    Spacer(minLength: Gap.item)
                    figure(goal)
                }
                HStack(spacing: Gap.item) {
                    icon("wrench.and.screwdriver.fill")
                    title(Words.Costs.chipNext(goal.facility, level: goal.level))
                    Spacer(minLength: Gap.item)
                    chevron
                }
            }
        } else {
            HStack(spacing: Gap.item) {
                icon("wrench.and.screwdriver.fill")
                title(Words.Costs.title)
                chevron
            }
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
    private func figure(_ goal: MuseumFacilityGoal) -> some View {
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

    private func bar(_ goal: MuseumFacilityGoal) -> some View {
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

    private func spoken(_ goal: MuseumFacilityGoal?, isReady: Bool) -> String {
        guard let goal else { return Words.Costs.title }
        if isReady { return Words.Costs.chipReady(goal.facility, level: goal.level) }
        return Words.Costs.chipSpoken(
            goal.facility, level: goal.level, now: goal.tickets, need: goal.price.tickets,
            materials: goal.shortMaterials
        )
    }
}
