import FinanceCore
import SwiftUI

// 缸位上的標籤：寫什麼、什麼樣子、點不點得到。畫在 3D 上（MuseumStage）和 3D 開不了時的清單（MuseumSiteList）用同一份。

/// 館現在在做什麼。平常是 nil。
enum MuseumMode: Equatable {
    /// 選今天的招牌缸。
    case star
    /// 搬家，裡面是要搬的那一缸。
    case move(Int)
}

/// 一個缸位的標籤。
struct MuseumSiteTag: Identifiable, Equatable {
    enum Look {
        case plain, star, can, void, held, aim, off
    }

    /// 第幾個缸位（全部館一起算）。
    let id: Int
    let title: String
    let popularity: Int?
    let look: Look
    let spoken: String

    var isEnabled: Bool { look != .off }

    /// 這一館 6 個缸位的標籤。還沒開的館是空的。
    static func all(in hall: Int, state: MuseumState, guest: MuseumGuest, mode: MuseumMode?) -> [MuseumSiteTag] {
        sites(in: hall, state: state).map { site in
            switch mode {
            case nil: plain(site, state: state)
            case .star: picking(site, state: state, guest: guest)
            case .move(let held): moving(site, held: held, state: state)
            }
        }
    }

    static func sites(in hall: Int, state: MuseumState) -> [Int] {
        let size = MuseumParams.standard.sitesPerHall
        return (hall * size..<(hall + 1) * size).filter { state.sites.indices.contains($0) }
    }

    /// 這個空位現在蓋不蓋得起，哪一種缸都算。只看同一種材料，自選材料要玩家自己選才補。
    static func canBuild(at site: Int, state: MuseumState) -> Bool {
        guard let price = MuseumRules.buildPrice(at: site, state: state), state.tickets >= price.tickets else {
            return false
        }
        return MuseumKind.allCases.contains {
            MuseumRules.payment(price.materials, of: $0, from: state, fills: false).short == 0
        }
    }

    private static func number(_ site: Int) -> Int { site % MuseumParams.standard.sitesPerHall + 1 }

    private static func plain(_ site: Int, state: MuseumState) -> MuseumSiteTag {
        guard let tank = state.tank(at: site) else {
            let can = canBuild(at: site, state: state)
            return MuseumSiteTag(
                id: site, title: can ? Words.MuseumHall.buildHere : Words.MuseumHall.emptySite, popularity: nil,
                look: can ? .can : .void,
                spoken: Words.MuseumHall.spokenSite(
                    number(site), [can ? Words.MuseumHall.spokenCanBuild : Words.MuseumHall.spokenVoid]
                )
            )
        }
        let popularity = MuseumIncome.score(at: site, state: state)?.popularity ?? 0
        var parts = [Words.Museum.tank(tank.kind), Words.MuseumHall.spokenPopularity(popularity)]
        let near = MuseumIncome.neighborPercent(for: tank.kind, at: site, state: state)
        if near != 0 { parts.append(Words.MuseumHall.spokenNeighbor(near)) }
        if state.star == site { parts.append(Words.MuseumHall.spokenStar) }
        return MuseumSiteTag(
            id: site, title: Words.Museum.tank(tank.kind), popularity: popularity,
            look: state.star == site ? .star : .plain, spoken: Words.MuseumHall.spokenSite(number(site), parts)
        )
    }

    private static func picking(_ site: Int, state: MuseumState, guest: MuseumGuest) -> MuseumSiteTag {
        guard let tank = state.tank(at: site) else {
            return MuseumSiteTag(
                id: site, title: Words.MuseumHall.emptySite, popularity: nil, look: .off,
                spoken: Words.MuseumHall.spokenSite(number(site), [Words.MuseumHall.emptySite])
            )
        }
        let wanted = MuseumIncome.wants(guest, tank: tank)
        let popularity = MuseumIncome.score(at: site, state: state)?.popularity ?? 0
        let name = Words.Museum.tank(tank.kind)
        let parts = [
            name, Words.MuseumHall.spokenPopularity(popularity),
            wanted ? Words.MuseumHall.pickThis : Words.MuseumHall.spokenNotWanted,
        ]
        return MuseumSiteTag(
            id: site, title: wanted ? Words.MuseumHall.pickThis : name, popularity: popularity,
            look: wanted ? .aim : .off, spoken: Words.MuseumHall.spokenSite(number(site), parts)
        )
    }

    private static func moving(_ site: Int, held: Int, state: MuseumState) -> MuseumSiteTag {
        let tank = state.tank(at: site)
        let isHeld = site == held
        let title = isHeld ? Words.MuseumHall.moving
            : tank == nil ? Words.MuseumHall.moveHere : Words.MuseumHall.swapHere
        let name = tank.map { Words.Museum.tank($0.kind) } ?? Words.MuseumHall.emptySite
        return MuseumSiteTag(
            id: site, title: title, popularity: nil, look: isHeld ? .held : .aim,
            spoken: Words.MuseumHall.spokenSite(number(site), [name, title])
        )
    }
}

/// 相鄰兩缸中間的加減。id 是前面那個缸位。
struct MuseumLinkTag: Identifiable, Equatable {
    let id: Int
    let percent: Int

    static func all(in hall: Int, state: MuseumState) -> [MuseumLinkTag] {
        MuseumSiteTag.sites(in: hall, state: state).dropLast().compactMap { site in
            guard let tank = state.tank(at: site), let next = state.tank(at: site + 1) else { return nil }
            let params = MuseumParams.standard
            return MuseumLinkTag(
                id: site, percent: tank.kind == next.kind ? params.samePercent : params.differentPercent
            )
        }
    }
}

// MARK: - 樣子

/// 缸位標籤的膠囊。
struct MuseumPill: View {
    let tag: MuseumSiteTag

    var body: some View {
        HStack(spacing: Gap.tight) {
            Text(tag.title).font(Typo.subheadline.font.weight(tag.look == .void ? .medium : .semibold))
            if let popularity = tag.popularity {
                Text(Words.MuseumHall.popularity)
                    .font(Typo.footnote.font.weight(.medium))
                    .foregroundStyle(isFilled ? Theme.onAccent : Theme.secondaryText)
                Text("\(popularity)").font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 3)
        .modifier(MuseumLifted(fill: fill, shape: .capsule))
        .overlay {
            if tag.look == .aim { Capsule().stroke(Theme.accent, lineWidth: 3) }
        }
        .fixedSize()
    }

    private var isFilled: Bool { tag.look == .star || tag.look == .held }

    private var ink: Color {
        switch tag.look {
        case .star, .held: Theme.onAccent
        case .can: Theme.onAccentSoft
        case .plain, .aim: Theme.primaryText
        case .void, .off: Theme.secondaryText
        }
    }

    private var fill: Color {
        switch tag.look {
        case .star, .held: Theme.accentFill
        case .can: Theme.accentSoft
        case .plain, .aim: Theme.card
        case .void, .off: Theme.background
        }
    }
}

/// 兩缸中間那個「+10%」。
struct MuseumLinkPill: View {
    let percent: Int

    var body: some View {
        Text(Words.MuseumHall.percent(percent))
            .font(Typo.caption.font.weight(.semibold).monospacedDigit())
            .foregroundStyle(percent < 0 ? Theme.crowdText : Theme.income)
            .padding(.horizontal, 6)
            .padding(.vertical, Gap.tight)
            .modifier(MuseumLifted(
                fill: percent < 0 ? Theme.crowdSoft : Theme.tintSoft(.income), shape: .rect(cornerRadius: 8)
            ))
            .fixedSize()
    }
}

/// 立體畫面開不了：同樣六個缸位排成清單，每一缸照樣點得到。
struct MuseumSiteList: View {
    let tags: [MuseumSiteTag]
    let onTap: (Int) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(tags) { tag in
                if tag.id != tags.first?.id { RowDivider() }
                Button {
                    onTap(tag.id)
                } label: {
                    HStack(spacing: Gap.group) {
                        MuseumPill(tag: tag)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(Typo.footnote.font.weight(.semibold))
                            .foregroundStyle(Theme.tertiaryText)
                    }
                    .frame(minHeight: Metric.row)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.row)
                .disabled(!tag.isEnabled)
                .accessibilityLabel(tag.spoken)
                .accessibilityIdentifier("museum-site-\(tag.id)")
            }
        }
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
