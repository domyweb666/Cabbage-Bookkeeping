import FinanceCore
import SwiftUI

// 立體畫面上設施的名字標籤：售票亭、導覽板（升級以後館中間那塊大板）、飼料間、繁殖室、表演池。
// 做法跟空地的標籤（MuseumLotTag）一樣，是 app 這一層貼上去的，不動模型。過濾設備每館都有，不貼，點得到就好。

/// 一樣設施的標籤。
struct MuseumFacilityTag: Identifiable, Equatable {
    let facility: MuseumFacility
    let title: String
    /// 後面多寫的一小段：繁殖室有幾隻小魚在等、今天是特展日。
    let extra: String?
    /// 樣子沿用空地那一套：can 是蓋得起，void 是還沒蓋也蓋不起，open 是蓋好的。
    let look: MuseumLotTag.Look
    let spoken: String
    /// 貼在哪裡（世界座標）。
    let point: SIMD3<Float>

    var id: String { facility.rawValue }

    /// 這一館要貼的幾顆。館還沒開、還不能蓋的設施都沒有。
    static func all(hall: Int, state: MuseumState, show: MuseumShowStatus) -> [MuseumFacilityTag] {
        var tags: [MuseumFacilityTag] = []
        // 導覽板有兩塊（大門邊的小板、館中間的大板），只貼大板：排在後面的那一塊。
        var boards: [Museum3DFacilitySpot] = []
        for spot in Museum3DPlan.facilities(state) where spot.hall == hall && spot.facility != .filter {
            if spot.facility == .board {
                boards.append(spot)
            } else {
                tags.append(make(spot, state: state, show: show))
            }
        }
        if boards.count > 1, let big = boards.last { tags.append(make(big, state: state, show: show)) }
        return tags
    }

    private static func make(
        _ spot: Museum3DFacilitySpot, state: MuseumState, show: MuseumShowStatus
    ) -> MuseumFacilityTag {
        let facility = spot.facility
        let level = state.level(of: facility)
        var extra: String?
        if facility == .nursery, !state.babies.isEmpty { extra = Words.Late.tagBabies(state.babies.count) }
        if facility == .pool, level > 0, show == .today { extra = Words.Late.showDay }
        let look: MuseumLotTag.Look = level > 0 || facility.isThereFromStart
            ? .open : MuseumRules.canUpgradeFacility(facility, state: state) ? .can : .void
        return MuseumFacilityTag(
            facility: facility, title: Words.Costs.facility(facility), extra: extra, look: look,
            spoken: Words.Late.tagSpoken(
                facility, status: MuseumFacilityFacts.status(facility, state: state), extra: extra
            ),
            point: MuseumScene.facilityPoint(spot)
        )
    }
}

/// 設施標籤的膠囊，樣子跟空地的 MuseumLotPill 同一套。
struct MuseumFacilityPill: View {
    let tag: MuseumFacilityTag
    /// 擠的時候只畫一個記號，名字留給讀螢幕念。
    var isShort = false

    var body: some View {
        Group {
            if isShort {
                Image(systemName: MuseumFacilityIcon.symbol(tag.facility))
                    .font(Typo.caption.font.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.large)
            } else {
                HStack(spacing: Gap.tight) {
                    Text(tag.title).font(Typo.subheadline.font.weight(tag.look == .void ? .medium : .semibold))
                    if let extra = tag.extra {
                        Text(extra)
                            .font(Typo.footnote.font.weight(.medium).monospacedDigit())
                            .foregroundStyle(Theme.secondaryText)
                    }
                }
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, isShort ? 7 : 10)
        .padding(.vertical, isShort ? 1 : 3)
        .modifier(MuseumLifted(fill: fill, shape: .capsule))
        .fixedSize()
    }

    private var ink: Color {
        switch tag.look {
        case .can: Theme.onAccentSoft
        case .open: Theme.primaryText
        case .void, .out: Theme.secondaryText
        }
    }

    private var fill: Color {
        switch tag.look {
        case .can: Theme.accentSoft
        case .open: Theme.card
        case .void, .out: Theme.background
        }
    }
}
