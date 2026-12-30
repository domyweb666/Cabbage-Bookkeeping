import FinanceCore
import SwiftUI

// 缸位上的標籤：寫什麼、什麼樣子、點不點得到。畫在 3D 上（MuseumStage）和 3D 開不了時的清單（MuseumSiteList）用同一份。

/// 館現在在做什麼。平常是 nil。
enum MuseumMode: Equatable {
    /// 搬家，裡面是要搬的那一缸。
    case move(Int)
}

/// 一個缸位的標籤。
struct MuseumSiteTag: Identifiable, Equatable {
    /// can 是修得起的壞缸，void 是還修不起的。
    enum Look {
        case plain, star, can, void, held, aim
    }

    /// 第幾個缸位（全部館一起算）。
    let id: Int
    let title: String
    let popularity: Int?
    let look: Look
    let spoken: String

    /// 這一館 6 個缸位的標籤。還沒開的館是空的。
    static func all(in hall: Int, state: MuseumState, mode: MuseumMode?) -> [MuseumSiteTag] {
        sites(in: hall, state: state).map { site in
            switch mode {
            case nil: plain(site, state: state)
            case .move(let held): moving(site, held: held, state: state)
            }
        }
    }

    static func sites(in hall: Int, state: MuseumState) -> [Int] {
        let size = MuseumParams.standard.sitesPerHall
        return (hall * size..<(hall + 1) * size).filter { state.sites.indices.contains($0) }
    }

    /// 這個空的缸現在修不修得起，哪一種缸都算。自選材料補得起也算：剛接手時手上只有自選材料。
    /// 要不要用自選材料補，還是到修缸的視窗自己選。
    static func canBuild(at site: Int, state: MuseumState) -> Bool {
        guard let price = MuseumRules.buildPrice(at: site, state: state), state.tickets >= price.tickets else {
            return false
        }
        return MuseumKind.allCases.contains {
            MuseumRules.payment(price.materials, of: $0, from: state, fills: true).short == 0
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
        if state.star == site { parts.append(Words.MuseumHall.spokenStar) }
        return MuseumSiteTag(
            id: site, title: Words.Museum.tank(tank.kind), popularity: popularity,
            look: state.star == site ? .star : .plain, spoken: Words.MuseumHall.spokenSite(number(site), parts)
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

/// 後場空地的標籤：沒蓋寫「空地」，蓋了寫店名，店沒貨多一個「沒貨」。
struct MuseumLotTag: Equatable {
    /// can 是蓋得起的空地，void 是還蓋不起的；open 是蓋好的，out 是沒貨的店。
    enum Look {
        case can, void, open, out
    }

    /// 第幾館。
    let hall: Int
    let title: String
    let look: Look
    let spoken: String

    /// 這一館的空地。館還沒開、空地還不能用（缸不到 3 個）是 nil。
    static func make(hall: Int, state: MuseumState) -> MuseumLotTag? {
        guard MuseumRules.lotsAreOpen(state), (0..<state.halls).contains(hall) else { return nil }
        guard let lot = state.lot(at: hall) else {
            let can = MuseumRules.canBuildLot(at: hall, state: state)
            return MuseumLotTag(
                hall: hall, title: Words.LotTags.empty, look: can ? .can : .void,
                spoken: can ? Words.LotTags.spokenCanBuild : Words.LotTags.spokenEmpty
            )
        }
        let isOut = lot.kind.isShop && lot.stock <= 0
        return MuseumLotTag(
            hall: hall, title: Words.Lots.name(lot.kind), look: isOut ? .out : .open,
            spoken: Words.LotTags.spoken(lot.kind, level: lot.level, isOut: isOut)
        )
    }
}

// MARK: - 樣子

/// 空地標籤的膠囊，樣子跟缸位的 MuseumPill 同一套。
struct MuseumLotPill: View {
    let tag: MuseumLotTag
    /// 擠的時候只畫一個記號，名字留給讀螢幕念。
    var isShort = false

    var body: some View {
        Group {
            if isShort {
                Image(systemName: symbol)
                    .font(Typo.caption.font.weight(.semibold))
                    .dynamicTypeSize(...DynamicTypeSize.large)
            } else {
                HStack(spacing: Gap.tight) {
                    Text(tag.title).font(Typo.subheadline.font.weight(tag.look == .void ? .medium : .semibold))
                    if tag.look == .out {
                        Text(Words.LotTags.out)
                            .font(Typo.footnote.font.weight(.medium))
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

    private var symbol: String {
        switch tag.look {
        case .can: "plus"
        case .void: "square.dashed"
        case .open: "bag"
        case .out: "shippingbox"
        }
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

/// 缸位標籤的膠囊。招牌和要搬的那一缸用深藍綠，金黃留給今天卡的主按鈕。
struct MuseumPill: View {
    let tag: MuseumSiteTag
    /// 擠的時候只寫人氣或一個記號，名字留給讀螢幕念。
    var isShort = false

    var body: some View {
        Group {
            if isShort { short } else { full }
        }
        .foregroundStyle(ink)
        .padding(.horizontal, isShort ? 7 : 10)
        .padding(.vertical, isShort ? 1 : 3)
        .modifier(MuseumLifted(fill: fill, shape: .capsule))
        .overlay {
            if tag.look == .aim { Capsule().stroke(Theme.accent, lineWidth: isShort ? 2 : 3) }
        }
        .fixedSize()
    }

    @ViewBuilder
    private var short: some View {
        Group {
            if let popularity = tag.popularity {
                Text("\(popularity)").monospacedDigit()
            } else {
                Image(systemName: symbol)
            }
        }
        .font(Typo.caption.font.weight(.semibold))
        .dynamicTypeSize(...DynamicTypeSize.large)
    }

    private var symbol: String {
        switch tag.look {
        case .can: "wrench.adjustable"
        case .void: "circle.dashed"
        case .held: "arrow.up"
        case .plain, .star, .aim: "arrow.down"
        }
    }

    private var full: some View {
        HStack(spacing: Gap.tight) {
            Text(tag.title).font(Typo.subheadline.font.weight(tag.look == .void ? .medium : .semibold))
            if let popularity = tag.popularity {
                Text(Words.MuseumHall.popularity)
                    .font(Typo.footnote.font.weight(.medium))
                    .foregroundStyle(isFilled ? Theme.card : Theme.secondaryText)
                Text("\(popularity)").font(Typo.subheadline.font.weight(.semibold).monospacedDigit())
            }
        }
    }

    private var isFilled: Bool { tag.look == .star || tag.look == .held }

    private var ink: Color {
        switch tag.look {
        case .star, .held: Theme.card
        case .can: Theme.onAccentSoft
        case .plain, .aim: Theme.primaryText
        case .void: Theme.secondaryText
        }
    }

    private var fill: Color {
        switch tag.look {
        case .star, .held: Theme.accent
        case .can: Theme.accentSoft
        case .plain, .aim: Theme.card
        case .void: Theme.background
        }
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
                .accessibilityLabel(tag.spoken)
                .accessibilityIdentifier("museum-site-\(tag.id)")
            }
        }
        .padding(.horizontal, Gap.cardPad)
        .background(Theme.card, in: .rect(cornerRadius: Theme.cardRadius, style: .continuous))
    }
}
