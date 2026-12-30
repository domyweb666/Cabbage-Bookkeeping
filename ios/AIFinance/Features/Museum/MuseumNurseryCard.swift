import FinanceCore
import SwiftUI

/// 繁殖室視窗裡「小魚」那一塊：幾隻在等、再幾個開館日生下一隻，每隻可以放進缸（選一個放得下的）或收起來。
/// 規則在 FinanceCore 的 MuseumLate（placeBaby、storeBaby），這裡只畫。字在 Words.Late。
struct MuseumNurseryCard: View {
    let state: MuseumState
    /// 第幾隻，放進哪個缸位。
    let onPlace: (Int, Int) -> Void
    /// 第幾隻收起來。
    let onStore: (Int) -> Void

    /// 正在幫第幾隻選缸。
    @State private var placing: Int?

    var body: some View {
        let babies = state.babies
        VStack(alignment: .leading, spacing: Gap.item) {
            Text(Words.Late.babiesTitle)
                .font(Typo.title3.font)
                .foregroundStyle(Theme.primaryText)
                .accessibilityAddTraits(.isHeader)
            line(
                babies.isEmpty
                    ? Words.Late.noneWaiting
                    : Words.Late.waiting(babies.count, room: MuseumParams.standard.nurseryRoom)
            )
            .accessibilityIdentifier("museum-nursery-count")
            line(nextLine).accessibilityIdentifier("museum-nursery-next")
            if !babies.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(babies.enumerated()), id: \.offset) { index, id in
                        if index > 0 { RowDivider() }
                        babyRow(index, id)
                    }
                }
                note(Words.Late.babiesNote)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("museum-nursery")
    }

    private var nextLine: String {
        let days = MuseumRules.daysToBaby(state) ?? 0
        if days > 0 { return Words.Late.nextBaby(days) }
        return MuseumRules.nurseryRoom(state) == 0 ? Words.Late.nurseryFull : Words.Late.babySoon
    }

    private func babyRow(_ index: Int, _ id: String) -> some View {
        let name = Words.Museum.fish(id)
        return VStack(alignment: .leading, spacing: Gap.item) {
            MuseumSplit {
                HStack(spacing: Gap.group) {
                    MuseumFishImage(id, size: Theme.Part.lotIconSmall)
                    Text(name)
                        .font(Typo.headline.font)
                        .foregroundStyle(Theme.primaryText)
                }
            } trailing: {
                HStack(spacing: Gap.item) {
                    Button {
                        Haptics.selected()
                        placing = placing == index ? nil : index
                    } label: {
                        MuseumSoftLabel(title: Words.Late.place)
                    }
                    .accessibilityLabel(Words.Late.placeSpoken(name))
                    .accessibilityIdentifier("museum-baby-place-\(index)")
                    Button {
                        placing = nil
                        onStore(index)
                    } label: {
                        MuseumSoftLabel(title: Words.Late.store)
                    }
                    .accessibilityLabel(Words.Late.storeSpoken(name))
                    .accessibilityIdentifier("museum-baby-store-\(index)")
                }
                .buttonStyle(.press)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            }
            if placing == index { tankList(index, id) }
        }
        .padding(.vertical, Gap.item)
    }

    /// 放得下這一隻的缸，一缸一列，點了就放進去。
    @ViewBuilder
    private func tankList(_ index: Int, _ id: String) -> some View {
        let size = MuseumParams.standard.sitesPerHall
        let need = MuseumFish.named(id)?.size.slots ?? 1
        let sites = state.sites.indices.filter { site in
            state.tank(at: site).map { MuseumRules.room(in: $0) >= need } ?? false
        }
        if sites.isEmpty {
            note(Words.Late.noRoom).accessibilityIdentifier("museum-baby-no-room")
        } else {
            note(Words.Late.pickTank)
            VStack(spacing: Gap.item) {
                ForEach(sites, id: \.self) { site in
                    if let tank = state.tank(at: site) {
                        Button {
                            placing = nil
                            onPlace(index, site)
                        } label: {
                            tankLabel(
                                Words.Late.tankTitle(hall: site / size, number: site % size + 1),
                                Words.Late.tankDetail(tank.kind, room: MuseumRules.room(in: tank))
                            )
                        }
                        .buttonStyle(.press)
                        .accessibilityIdentifier("museum-baby-tank-\(site)")
                    }
                }
            }
        }
    }

    private func tankLabel(_ title: String, _ detail: String) -> some View {
        HStack(spacing: Gap.item) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Typo.subheadline.font.weight(.semibold))
                    .foregroundStyle(Theme.primaryText)
                Text(detail)
                    .font(Typo.footnote.font.monospacedDigit())
                    .foregroundStyle(Theme.secondaryText)
            }
            Spacer(minLength: Gap.item)
            Image(systemName: "chevron.right")
                .font(Typo.footnote.font.weight(.semibold))
                .foregroundStyle(Theme.tertiaryText)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, Gap.group)
        .padding(.vertical, Gap.item)
        .frame(maxWidth: .infinity, minHeight: Metric.touch, alignment: .leading)
        .background(Theme.hallSoft, in: .rect(cornerRadius: Theme.Part.hallTankRadius, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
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
